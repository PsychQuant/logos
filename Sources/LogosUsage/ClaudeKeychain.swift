import Foundation
import CryptoKit
import LogosAccounts
import Security

/// OAuth credentials Claude Code stores in the login Keychain.
///
/// READ-ONLY by design: MultiStats reads a token to make a single in-memory
/// usage request and nothing more. It never writes, refreshes, or persists a
/// token, and never logs one. An expired token surfaces as a display state,
/// not an automatic refresh.
public struct StoredCredentials: Equatable, Sendable {
    public let accessToken: String
    public let refreshToken: String?
    public let expiresAt: Date?
    public let subscriptionType: String?

    public init(
        accessToken: String,
        refreshToken: String? = nil,
        expiresAt: Date? = nil,
        subscriptionType: String? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.subscriptionType = subscriptionType
    }

    /// Whether the access token is past its expiry as of `now`. Unknown expiry
    /// is treated as not-expired — let the API return 401 rather than
    /// pre-emptively hiding an account.
    public func isExpired(asOf now: Date) -> Bool {
        guard let expiresAt else { return false }
        return now >= expiresAt
    }
}

/// Computes Keychain service names and parses stored credentials. Pure logic —
/// no Keychain or network access — so it is fully unit-testable.
public enum ClaudeKeychain {
    static let baseService = "Claude Code-credentials"

    /// The generic-password service name Claude Code stores credentials under.
    ///
    /// - default account (`~/.claude`, no `CLAUDE_CONFIG_DIR`): the bare
    ///   `"Claude Code-credentials"`.
    /// - `CLAUDE_CONFIG_DIR` account (Logos): suffixed with the first 8 hex
    ///   chars of the SHA-256 of the config dir's absolute path (confirmed by
    ///   matching live Keychain items).
    public static func serviceName(forConfigDir configDir: URL, isDefault: Bool) -> String {
        guard !isDefault else { return baseService }
        let path = configDir.standardizedFileURL.path
        let digest = SHA256.hash(data: Data(path.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "\(baseService)-\(hex.prefix(8))"
    }

    /// Whether `service` is one of claude's own credential service names — the bare
    /// entry, or the bare entry plus `-` and 8 lowercase hex chars (#120).
    ///
    /// Bounds what the silent security(1) read path may target, so the reader is not
    /// a general "read any generic password" primitive.
    public static func isKnownServiceName(_ service: String) -> Bool {
        if service == baseService { return true }
        let prefix = baseService + "-"
        guard service.hasPrefix(prefix) else { return false }
        // ASCII bytes, deliberately NOT Character.isHexDigit: Swift's is Unicode-aware
        // and its Hex_Digit property admits fullwidth forms, so `ａｂｃ１２３４５`
        // satisfied `isHexDigit && !isUppercase` and passed a check that claims to
        // accept only the 8-char lowercase-hex suffix `serviceName` can produce.
        let asciiHexDigits = Set("0123456789abcdef".utf8)
        let suffix = service.dropFirst(prefix.count).utf8
        return suffix.count == 8 && suffix.allSatisfy { asciiHexDigits.contains($0) }
    }

    /// Parses the `claudeAiOauth` object out of raw credentials JSON. Returns
    /// nil for malformed data or a missing/empty access token. `expiresAt` in
    /// the stored JSON is Unix epoch **milliseconds**.
    public static func parseCredentials(fromData data: Data) -> StoredCredentials? {
        struct Envelope: Decodable {
            struct OAuth: Decodable {
                let accessToken: String?
                let refreshToken: String?
                let expiresAt: Double?
                let subscriptionType: String?
            }
            let claudeAiOauth: OAuth?
        }
        guard let oauth = (try? JSONDecoder().decode(Envelope.self, from: data))?.claudeAiOauth,
              let token = oauth.accessToken, !token.isEmpty else { return nil }
        return StoredCredentials(
            accessToken: token,
            refreshToken: oauth.refreshToken,
            expiresAt: oauth.expiresAt.map { Date(timeIntervalSince1970: $0 / 1000) },
            subscriptionType: oauth.subscriptionType)
    }
}

/// Abstracts the actual Keychain lookup so callers can inject a fake in tests.
public protocol KeychainReading: Sendable {
    /// Raw generic-password data for `service`, or nil if absent / denied.
    func readGenericPassword(service: String) -> Data?
}

/// Live `KeychainReading` backed by the Security framework. Read-only:
/// only ever issues `SecItemCopyMatching`, never `SecItemAdd`/`Update`/`Delete`.
public struct SystemKeychainReader: KeychainReading {
    public init() {}

    public func readGenericPassword(service: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return data
    }
}

/// Reads Claude Code's credential items through `/usr/bin/security` (#120).
///
/// Why not `SecItemCopyMatching`: macOS gates a keychain read on **two**
/// independent lists and the read must pass both — the item's ACL
/// trusted-application list, and its `partition_id` list. claude's credential
/// write resets the partition list to `apple-tool:`, stripping
/// `teamid:6W377FS7BS`, so a `SecItemCopyMatching` read fails the partition gate
/// and macOS demands the login-keychain password — on every open, no matter how
/// many times the user grants 永遠允許 (the grant lands in the ACL, which was
/// never the failing gate). `/usr/bin/security` is itself inside `apple-tool:`,
/// so reading through it does not depend on a team ID that claude's next write
/// strips. That is the mechanism; it is **not** a proof of silence. The silent
/// read was observed from a terminal against both then-prompting items, and every
/// test here mocks the subprocess — whether a GUI-launched Logos gets the same
/// result is unverified in-app (#120). Treat "does not prompt" as expected, not
/// demonstrated, until that check is run.
///
/// READ-ONLY. The only subcommand ever issued is `find-generic-password`; the
/// `security` write forms are banned package-wide by `RedLineScopeTests`, which
/// was amended alongside this type rather than left asserting a rule the code no
/// longer follows.
public struct SecurityCLIKeychainReader: KeychainReading {
    /// Runs `/usr/bin/security` with `arguments`, yielding its exit status and
    /// stdout, or nil when the process could not be launched. Injected so tests
    /// never spawn a real process.
    public typealias Runner = @Sendable ([String]) -> (status: Int32, stdout: Data)?

    /// A wedged `security` child must not hang the read forever: `securityd` can
    /// stall, and the caller sits on a detached task that does not inherit
    /// cancellation, so without a bound the fallback would never run either.
    static let timeout: TimeInterval = 10

    private let run: Runner

    /// Production initializer. Deliberately does **not** expose the runner as a
    /// default argument: a `public` default argument is evaluated in the client
    /// module, which would force `launch` to be `public` too — and `launch` is an
    /// arbitrary-argv `/usr/bin/security` executor. Exporting it would hand every
    /// target (`Sources/Logos` depends on this module) a literal-free way to issue
    /// `security` **write** subcommands, defeating the package-wide ban added in
    /// the same change as this type. Keeping it internal closes that hole.
    public init() {
        self.init(run: Self.launch)
    }

    /// Test seam.
    public init(run: @escaping Runner) {
        self.run = run
    }

    public func readGenericPassword(service: String) -> Data? {
        // Bound the item domain in code, not by convention. Reading through
        // security(1) is *silent*, so an unvalidated service name would make this a
        // prompt-free "read any generic password" primitive — a strictly larger set
        // than Logos was ever granted, with no user-visible authorization step.
        guard ClaudeKeychain.isKnownServiceName(service) else { return nil }

        // The secret arrives on stdout; argv carries only the service name, so it
        // is never exposed through ps(1).
        guard let result = run(["find-generic-password", "-s", service, "-w"]),
              result.status == 0
        else { return nil }
        return Self.decodingHexDumpIfNeeded(Self.strippingTrailingNewline(result.stdout))
    }

    /// security(1) terminates the printed password with a newline that is not
    /// part of the stored payload.
    static func strippingTrailingNewline(_ data: Data) -> Data {
        guard data.last == 0x0A else { return data }
        return data.dropLast()
    }

    /// security(1) prints the payload as lowercase hex when it is not valid UTF-8.
    /// Decode that here — it is a quirk of this transport and belongs to this type.
    ///
    /// Only accepted when the decoded bytes actually parse as credentials, so a
    /// payload that is *legitimately* all hex characters is never corrupted.
    static func decodingHexDumpIfNeeded(_ data: Data) -> Data {
        guard !data.isEmpty, data.count % 2 == 0,
              let text = String(data: data, encoding: .utf8),
              text.utf8.count == data.count,
              text.allSatisfy({ $0.isHexDigit && !$0.isUppercase })
        else { return data }

        var decoded = Data(capacity: text.count / 2)
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: 2)
            guard let byte = UInt8(text[index..<next], radix: 16) else { return data }
            decoded.append(byte)
            index = next
        }
        return ClaudeKeychain.parseCredentials(fromData: decoded) != nil ? decoded : data
    }

    /// Live runner. stderr and stdin are both `/dev/null` — a failure message can
    /// never be mistaken for payload, and a non-interactive child handling a secret
    /// gets no inherited input source. stdout is drained on a background queue under
    /// a timeout: draining before `waitUntilExit()` is deadlock-free for any payload
    /// size, but `readDataToEndOfFile()` alone is unbounded, so a stalled child is
    /// terminated (then killed) rather than waited on forever.
    ///
    /// Internal by design — see `init()`.
    static let launch: Runner = { arguments in
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = arguments
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }

        final class Box: @unchecked Sendable { var data = Data() }
        let box = Box()
        let drained = DispatchSemaphore(value: 0)
        let exited = DispatchSemaphore(value: 0)
        let handle = stdout.fileHandleForReading
        // Exit and EOF are separate events: a child can close stdout and still hang.
        // Waiting only on EOF (and then calling the unbounded `waitUntilExit()`) let
        // exactly that case slip past the deadline, so both are bounded here and no
        // unbounded wait remains on any path.
        process.terminationHandler = { _ in exited.signal() }

        DispatchQueue.global(qos: .userInitiated).async {
            box.data = handle.readDataToEndOfFile()
            drained.signal()
        }

        let deadline = DispatchTime.now() + SecurityCLIKeychainReader.timeout
        func abandon() -> (status: Int32, stdout: Data)? {
            process.terminate()
            if exited.wait(timeout: .now() + 2) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 2)
            }
            _ = drained.wait(timeout: .now() + 2)   // release the drain thread if it can be released
            return nil
        }

        guard drained.wait(timeout: deadline) == .success else { return abandon() }
        guard exited.wait(timeout: deadline) == .success else { return abandon() }
        return (status: process.terminationStatus, stdout: box.data)
    }
}

/// Falls through to `secondary` only when `primary` could not **read** the item
/// (#120).
///
/// An earlier revision gated the fallback on `parseCredentials` succeeding. That
/// was wrong in a way the tests then locked in: `parseCredentials` returns nil for
/// a present-but-empty `accessToken`, so every logged-out account failed the
/// primary on every refresh and fell through to `SecItemCopyMatching` — the
/// password dialog this whole change exists to remove, forever, for exactly the
/// accounts that are merely signed out. The one case that justified the parse gate
/// (security(1)'s hex output for a non-UTF8 payload) is handled where it belongs,
/// inside `SecurityCLIKeychainReader`.
///
/// The invariant: content the primary read successfully is never a reason to fall
/// back. The secondary reads the same item and would yield the same unparseable
/// content — it buys nothing and costs a prompt.
public struct FallbackKeychainReader: KeychainReading {
    let primary: any KeychainReading      // internal: pinned by the default-wiring test
    let secondary: any KeychainReading

    public init(primary: any KeychainReading, secondary: any KeychainReading) {
        self.primary = primary
        self.secondary = secondary
    }

    public func readGenericPassword(service: String) -> Data? {
        primary.readGenericPassword(service: service)
            ?? secondary.readGenericPassword(service: service)
    }
}

/// Reads and parses an account's stored credentials, wiring the service-name
/// computation to the injected Keychain backend.
public struct KeychainCredentialsReader: Sendable {
    private let keychain: KeychainReading

    /// The production read path: security(1) first, Security-framework as fallback
    /// (#120). Named rather than inlined as a default argument so a test can pin it —
    /// the user-visible fix IS this wiring, and while it was anonymous, reverting it
    /// (fully undoing #120) left the entire suite green.
    ///
    /// The fallback keeps behaviour no worse than before **when the primary read is
    /// in fact silent**; if that premise fails, a caller could see the primary's
    /// dialog and then the secondary's. That is the same unverified premise the type
    /// doc records, not an independent risk. It applies when `/usr/bin/security` is
    /// unavailable or an item lacks the `apple-tool:` partition: we land back on
    /// `SecItemCopyMatching`, prompt and all, rather than failing to read at all.
    public static let defaultKeychain: any KeychainReading = FallbackKeychainReader(
        primary: SecurityCLIKeychainReader(), secondary: SystemKeychainReader())

    public init(keychain: KeychainReading = KeychainCredentialsReader.defaultKeychain) {
        self.keychain = keychain
    }

    /// The reader this instance will actually use. Internal, for the wiring pin only:
    /// asserting on `defaultKeychain` alone pinned an inert constant — reverting this
    /// initializer's default argument undid #120 completely with the whole suite green.
    var backing: any KeychainReading { keychain }

    public func credentials(for account: DiscoveredAccount) -> StoredCredentials? {
        let service = ClaudeKeychain.serviceName(
            forConfigDir: account.configDir, isDefault: account.isDefault)
        guard let data = keychain.readGenericPassword(service: service) else { return nil }
        return ClaudeKeychain.parseCredentials(fromData: data)
    }
}
