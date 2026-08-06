import Foundation
import Testing
@testable import LogosUsage
import LogosAccounts

@Suite("ClaudeKeychain")
struct ClaudeKeychainTests {
    // MARK: serviceName

    @Test("default account uses the bare service name")
    func defaultServiceName() {
        let dir = URL(fileURLWithPath: "/Users/anyone/.claude")
        #expect(ClaudeKeychain.serviceName(forConfigDir: dir, isDefault: true) == "Claude Code-credentials")
    }

    @Test("per-account service name appends sha256[:8] of the config dir path")
    func perAccountServiceName() {
        // Machine-independent vector: sha256("/home/test/.claude")[:8] == "4f77d40a"
        let dir = URL(fileURLWithPath: "/home/test/.claude")
        #expect(ClaudeKeychain.serviceName(forConfigDir: dir, isDefault: false)
            == "Claude Code-credentials-4f77d40a")
    }

    @Test("per-account suffix is 8 lowercase hex chars and path-sensitive")
    func suffixShapeAndSensitivity() {
        let a = ClaudeKeychain.serviceName(
            forConfigDir: URL(fileURLWithPath: "/a/.claude"), isDefault: false)
        let b = ClaudeKeychain.serviceName(
            forConfigDir: URL(fileURLWithPath: "/b/.claude"), isDefault: false)
        #expect(a != b)
        let suffix = a.replacingOccurrences(of: "Claude Code-credentials-", with: "")
        #expect(suffix.count == 8)
        #expect(suffix.allSatisfy { "0123456789abcdef".contains($0) })
    }

    // MARK: parseCredentials

    private static let validJSON = Data(#"""
    {
      "claudeAiOauth": {
        "accessToken": "tok-abc",
        "refreshToken": "ref-xyz",
        "expiresAt": 1751461200000,
        "scopes": ["user:inference"],
        "subscriptionType": "max",
        "rateLimitTier": "max_20x"
      }
    }
    """#.utf8)

    @Test("parses access token, expiry (ms → Date), and subscription type")
    func parsesCredentials() throws {
        let creds = try #require(ClaudeKeychain.parseCredentials(fromData: Self.validJSON))
        #expect(creds.accessToken == "tok-abc")
        #expect(creds.refreshToken == "ref-xyz")
        #expect(creds.subscriptionType == "max")
        // 1751461200000 ms == 1751461200 s
        #expect(creds.expiresAt == Date(timeIntervalSince1970: 1751461200))
    }

    @Test("missing claudeAiOauth yields nil")
    func missingOAuth() {
        #expect(ClaudeKeychain.parseCredentials(fromData: Data(#"{"other": 1}"#.utf8)) == nil)
    }

    @Test("empty access token yields nil")
    func emptyToken() {
        let json = Data(#"{"claudeAiOauth": {"accessToken": ""}}"#.utf8)
        #expect(ClaudeKeychain.parseCredentials(fromData: json) == nil)
    }

    @Test("malformed JSON yields nil, not a crash")
    func malformed() {
        #expect(ClaudeKeychain.parseCredentials(fromData: Data("not json {{{".utf8)) == nil)
    }

    @Test("missing expiresAt leaves date nil but still parses the token")
    func missingExpiry() throws {
        let json = Data(#"{"claudeAiOauth": {"accessToken": "t"}}"#.utf8)
        let creds = try #require(ClaudeKeychain.parseCredentials(fromData: json))
        #expect(creds.accessToken == "t")
        #expect(creds.expiresAt == nil)
    }

    // MARK: isExpired

    @Test("isExpired compares against expiry; unknown expiry is treated valid")
    func expiryLogic() {
        let expiry = Date(timeIntervalSince1970: 1000)
        let creds = StoredCredentials(accessToken: "t", expiresAt: expiry)
        #expect(creds.isExpired(asOf: Date(timeIntervalSince1970: 1001)) == true)
        #expect(creds.isExpired(asOf: Date(timeIntervalSince1970: 999)) == false)

        let noExpiry = StoredCredentials(accessToken: "t", expiresAt: nil)
        #expect(noExpiry.isExpired(asOf: Date(timeIntervalSince1970: 9_999_999)) == false)
    }
}

/// In-memory `KeychainReading` for tests — maps service name → raw data.
private struct StubKeychain: KeychainReading {
    let store: [String: Data]
    func readGenericPassword(service: String) -> Data? { store[service] }
}

@Suite("KeychainCredentialsReader")
struct KeychainCredentialsReaderTests {
    @Test("resolves the service name and parses the stored credentials")
    func readsAndParses() throws {
        let account = DiscoveredAccount(
            configDir: URL(fileURLWithPath: "/home/test/.claude"),
            isDefault: false, identity: nil)
        let service = ClaudeKeychain.serviceName(
            forConfigDir: account.configDir, isDefault: account.isDefault)
        let json = Data(#"{"claudeAiOauth": {"accessToken": "tok-1"}}"#.utf8)

        let reader = KeychainCredentialsReader(keychain: StubKeychain(store: [service: json]))
        let creds = try #require(reader.credentials(for: account))
        #expect(creds.accessToken == "tok-1")
    }

    @Test("absent Keychain item yields nil, no crash")
    func absentItem() {
        let account = DiscoveredAccount(
            configDir: URL(fileURLWithPath: "/home/test/.claude"),
            isDefault: false, identity: nil)
        let reader = KeychainCredentialsReader(keychain: StubKeychain(store: [:]))
        #expect(reader.credentials(for: account) == nil)
    }
}

// MARK: - #120: security(1) read path

/// Records the argv the reader would hand to `/usr/bin/security` and replays a
/// canned result, so no test ever spawns a real process.
private final class RunnerSpy: @unchecked Sendable {
    private(set) var invocations: [[String]] = []
    private let result: (status: Int32, stdout: Data)?

    init(result: (status: Int32, stdout: Data)?) { self.result = result }

    func run(_ arguments: [String]) -> (status: Int32, stdout: Data)? {
        invocations.append(arguments)
        return result
    }
}

/// Counts reads so a test can prove the secondary was *not* consulted.
private final class CountingKeychain: KeychainReading, @unchecked Sendable {
    private(set) var readCount = 0
    private let data: Data?

    init(data: Data?) { self.data = data }

    func readGenericPassword(service: String) -> Data? {
        readCount += 1
        return data
    }
}

private let credentialsJSON = Data(#"{"claudeAiOauth": {"accessToken": "tok-cli"}}"#.utf8)

@Suite("SecurityCLIKeychainReader (#120)")
struct SecurityCLIKeychainReaderTests {
    @Test("exit 0 yields stdout with the trailing newline stripped")
    func trimsTrailingNewline() throws {
        // security(1) terminates the printed password with a newline that is not
        // part of the stored payload; leaving it in makes JSON parsing brittle.
        let spy = RunnerSpy(result: (status: 0, stdout: credentialsJSON + Data("\n".utf8)))
        let reader = SecurityCLIKeychainReader(run: spy.run)

        let data = try #require(reader.readGenericPassword(service: "Claude Code-credentials"))
        #expect(data == credentialsJSON)
        #expect(ClaudeKeychain.parseCredentials(fromData: data)?.accessToken == "tok-cli")
    }

    @Test("non-zero exit yields nil")
    func nonZeroExitYieldsNil() {
        // 44 == errSecItemNotFound as surfaced by security(1).
        let reader = SecurityCLIKeychainReader(run: RunnerSpy(result: (status: 44, stdout: Data())).run)
        #expect(reader.readGenericPassword(service: "Claude Code-credentials") == nil)
    }

    @Test("a runner that cannot launch yields nil, not a crash")
    func launchFailureYieldsNil() {
        let reader = SecurityCLIKeychainReader(run: RunnerSpy(result: nil).run)
        #expect(reader.readGenericPassword(service: "Claude Code-credentials") == nil)
    }

    @Test("argv is exactly the read form and carries no credential material")
    func argvIsReadOnlyForm() throws {
        // Guards the primary leak channel: argv is world-readable via ps(1), so the
        // secret must arrive on stdout only. Pinning the exact form also keeps a
        // write subcommand from ever being introduced here by accident.
        let spy = RunnerSpy(result: (status: 0, stdout: credentialsJSON))
        let reader = SecurityCLIKeychainReader(run: spy.run)
        _ = reader.readGenericPassword(service: "Claude Code-credentials-abc12345")

        let argv = try #require(spy.invocations.first)
        #expect(argv == ["find-generic-password", "-s", "Claude Code-credentials-abc12345", "-w"])
        #expect(!argv.contains { $0.contains("tok-cli") })
    }

    @Test("an unknown service name is refused without running security(1)")
    func refusesUnknownServiceName() {
        // Verify R1 HIGH-6: the reader is a prompt-free "read any generic password"
        // primitive. Bound it to claude's own service-name domain in code, rather
        // than relying on the one call site that happens to be careful.
        let spy = RunnerSpy(result: (status: 0, stdout: credentialsJSON))
        let reader = SecurityCLIKeychainReader(run: spy.run)

        #expect(reader.readGenericPassword(service: "Some Other App-credentials") == nil)
        #expect(reader.readGenericPassword(service: "Claude Code-credentials-NOTHEX!") == nil)
        #expect(reader.readGenericPassword(service: "Claude Code-credentials-abc") == nil)
        #expect(spy.invocations.isEmpty, "security(1) must not run at all for a refused service name")
    }

    @Test("hex-dumped output is decoded here rather than delegated to a prompting reader")
    func decodesHexDump() throws {
        // security(1) prints hex when the stored payload is not valid UTF-8. That is
        // the ONE case the old parse-gated fallback existed for — decoding it here
        // keeps the fallback about read failure only (verify R1 HIGH-2).
        let hex = credentialsJSON.map { String(format: "%02x", $0) }.joined()
        let reader = SecurityCLIKeychainReader(run: RunnerSpy(result: (status: 0, stdout: Data(hex.utf8))).run)

        let data = try #require(reader.readGenericPassword(service: "Claude Code-credentials"))
        #expect(ClaudeKeychain.parseCredentials(fromData: data)?.accessToken == "tok-cli")
    }

    @Test("plain JSON output is not mistaken for a hex dump")
    func doesNotHexDecodePlainJSON() throws {
        let reader = SecurityCLIKeychainReader(run: RunnerSpy(result: (status: 0, stdout: credentialsJSON)).run)
        let data = try #require(reader.readGenericPassword(service: "Claude Code-credentials"))
        #expect(data == credentialsJSON)
    }
}

@Suite("FallbackKeychainReader (#120)")
struct FallbackKeychainReaderTests {
    @Test("a successful primary read wins and the secondary is never consulted")
    func successfulPrimaryWins() throws {
        let secondary = CountingKeychain(data: Data(#"{"claudeAiOauth": {"accessToken": "from-secondary"}}"#.utf8))
        let reader = FallbackKeychainReader(
            primary: CountingKeychain(data: credentialsJSON), secondary: secondary)

        let data = try #require(reader.readGenericPassword(service: "svc"))
        #expect(ClaudeKeychain.parseCredentials(fromData: data)?.accessToken == "tok-cli")
        #expect(secondary.readCount == 0)
    }

    @Test("content the primary read successfully is NOT a reason to fall back")
    func unparseableContentDoesNotFallBack() throws {
        // Verify R1 HIGH-2 (logic + codex + DA, independently): gating the fallback on
        // `parseCredentials` turned every present-but-unparseable item into a fall
        // through to SecItemCopyMatching — i.e. into the password dialog #120 exists
        // to remove. A logged-out account is the common case: `parseCredentials`
        // returns nil for an empty accessToken, so EVERY refresh would prompt, forever.
        //
        // The item was read successfully; its content simply isn't credentials. The
        // secondary would read the same item and yield the same nil — the fallback
        // buys nothing and costs a prompt. So: fall back on read FAILURE only.
        let loggedOut = Data(#"{"claudeAiOauth": {"accessToken": ""}}"#.utf8)
        let secondary = CountingKeychain(data: Data(#"{"claudeAiOauth": {"accessToken": "from-secondary"}}"#.utf8))
        let reader = FallbackKeychainReader(
            primary: CountingKeychain(data: loggedOut), secondary: secondary)

        #expect(reader.readGenericPassword(service: "svc") == loggedOut)
        #expect(secondary.readCount == 0, "a logged-out account must not trigger the prompting path")
    }

    @Test("a nil primary result falls back to the secondary")
    func nilPrimaryFallsBack() throws {
        let secondaryJSON = Data(#"{"claudeAiOauth": {"accessToken": "from-secondary"}}"#.utf8)
        let reader = FallbackKeychainReader(
            primary: CountingKeychain(data: nil),
            secondary: CountingKeychain(data: secondaryJSON))

        let data = try #require(reader.readGenericPassword(service: "svc"))
        #expect(ClaudeKeychain.parseCredentials(fromData: data)?.accessToken == "from-secondary")
    }

    @Test("both readers failing yields nil")
    func bothFailingYieldsNil() {
        let reader = FallbackKeychainReader(
            primary: CountingKeychain(data: nil), secondary: CountingKeychain(data: nil))
        #expect(reader.readGenericPassword(service: "svc") == nil)
    }
}

@Suite("KeychainCredentialsReader default wiring (#120)")
struct KeychainCredentialsReaderDefaultTests {
    /// Verify R1 HIGH-4: the two readers were tested in isolation while the wiring
    /// that makes them the production path was not — reverting the default to
    /// `SystemKeychainReader()`, i.e. fully undoing #120, left all 730 tests green.
    /// The user-visible fix IS the default, so the default is what must be pinned.
    /// Round 2 correction: the first version of this pin asserted on
    /// `defaultKeychain` alone — an **inert constant**. The chain that actually
    /// carries #120 into production has three links, and reverting *either of the
    /// other two* undid the fix completely with all 734 tests green (reproduced
    /// empirically, in the round-2 review and again by the author). Each link now
    /// gets its own assertion.
    @Test("link (a): the named default is the security(1) reader backed by the SecItem reader")
    func linkA_defaultConstantIsComposedCorrectly() throws {
        let fallback = try #require(
            KeychainCredentialsReader.defaultKeychain as? FallbackKeychainReader,
            "defaultKeychain must be a FallbackKeychainReader")
        #expect(fallback.primary is SecurityCLIKeychainReader)
        #expect(fallback.secondary is SystemKeychainReader)
    }

    @Test("link (b): KeychainCredentialsReader() actually uses that default")
    func linkB_credentialsReaderUsesTheDefault() throws {
        // Reverting `init`'s default argument to SystemKeychainReader() leaves link (a)
        // defined but unreferenced — the exact revert that previously slipped through.
        let fallback = try #require(
            KeychainCredentialsReader().backing as? FallbackKeychainReader,
            "KeychainCredentialsReader() must default to the security(1) read path")
        #expect(fallback.primary is SecurityCLIKeychainReader)
        #expect(fallback.secondary is SystemKeychainReader)
    }

    @MainActor
    @Test("link (c): an AccountUsageModel built without an injected reader uses it too")
    func linkC_accountUsageModelUsesTheDefault() throws {
        // The last link, and the one no round-1 or round-2 reviewer except the DA named:
        // AccountUsageModel's own default argument is what RegistryUsageModel's factory
        // relies on, so reverting it undoes #120 for every row in 帳號用量.
        let account = DiscoveredAccount(
            configDir: URL(fileURLWithPath: "/home/test/.claude"), isDefault: false, identity: nil)
        let model = AccountUsageModel(account: account)
        let fallback = try #require(
            model.credentialsReaderForTesting.backing as? FallbackKeychainReader,
            "AccountUsageModel(account:) must default to the security(1) read path")
        #expect(fallback.primary is SecurityCLIKeychainReader)
        #expect(fallback.secondary is SystemKeychainReader)
    }
}

@Suite("ClaudeKeychain service-name domain (#120)")
struct ServiceNameDomainTests {
    /// Generator↔validator coupling: `serviceName` produces the names, and
    /// `isKnownServiceName` gates the silent read path against them. If they ever
    /// drift, every read is refused and #120 regresses **silently and totally** —
    /// so the relationship is pinned rather than left to two independent edits.
    @Test("every name serviceName can produce is accepted by the validator")
    func generatorOutputAlwaysValidates() {
        #expect(ClaudeKeychain.isKnownServiceName(
            ClaudeKeychain.serviceName(forConfigDir: URL(fileURLWithPath: "/any/.claude"), isDefault: true)))
        for path in ["/home/test/.claude", "/a/.claude", "/b/.claude",
                     "/Users/x/.logos/accounts/ABC-123/.claude", "/tmp/空白/.claude"] {
            let name = ClaudeKeychain.serviceName(
                forConfigDir: URL(fileURLWithPath: path), isDefault: false)
            #expect(ClaudeKeychain.isKnownServiceName(name), "validator rejected its own generator's output: \(name)")
        }
    }

    @Test("fullwidth Unicode hex look-alikes are rejected")
    func rejectsFullwidthHexLookalikes() {
        // Swift's Character.isHexDigit is Unicode-aware: the fullwidth forms below
        // satisfy `isHexDigit && !isUppercase` and passed the first validator.
        #expect(!ClaudeKeychain.isKnownServiceName("Claude Code-credentials-ａｂｃ１２３４５"))
        #expect(!ClaudeKeychain.isKnownServiceName("Claude Code-credentials-１２３４５６７８"))
        #expect(!ClaudeKeychain.isKnownServiceName("Claude Code-credentials-ABCDEF12"))
        #expect(!ClaudeKeychain.isKnownServiceName("Claude Code-credentials-abcdef1"))
        #expect(!ClaudeKeychain.isKnownServiceName("Claude Code-credentials-abcdef123"))
        #expect(ClaudeKeychain.isKnownServiceName("Claude Code-credentials-abcdef12"))
    }
}
