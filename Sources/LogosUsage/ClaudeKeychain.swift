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
/// so reading through it is silent and *stays* silent across claude's rewrites:
/// durable by construction, rather than by re-winning a partition entry that
/// keeps being stripped.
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

    private let run: Runner

    public init(run: @escaping Runner = SecurityCLIKeychainReader.launch) {
        self.run = run
    }

    public func readGenericPassword(service: String) -> Data? {
        // The secret arrives on stdout; argv carries only the service name, so it
        // is never exposed through ps(1).
        guard let result = run(["find-generic-password", "-s", service, "-w"]),
              result.status == 0
        else { return nil }
        return Self.strippingTrailingNewline(result.stdout)
    }

    /// security(1) terminates the printed password with a newline that is not
    /// part of the stored payload.
    static func strippingTrailingNewline(_ data: Data) -> Data {
        guard data.last == 0x0A else { return data }
        return data.dropLast()
    }

    /// Live runner. stderr is discarded so a failure message can never be mistaken
    /// for payload; stdout is drained before `waitUntilExit()` so the call is
    /// deadlock-free regardless of payload size.
    public static let launch: Runner = { arguments in
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = arguments
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (status: process.terminationStatus, stdout: data)
    }
}

/// Tries `primary`, accepting its result **only if it parses as credentials**,
/// and otherwise falls through to `secondary` (#120).
///
/// The parse check is what makes the fallback real. security(1) prints hex for a
/// non-UTF8 payload — exit 0 with non-nil data that is not credentials JSON — so
/// a plain `primary ?? secondary` would accept that garbage and never fall back.
public struct FallbackKeychainReader: KeychainReading {
    private let primary: any KeychainReading
    private let secondary: any KeychainReading

    public init(primary: any KeychainReading, secondary: any KeychainReading) {
        self.primary = primary
        self.secondary = secondary
    }

    public func readGenericPassword(service: String) -> Data? {
        if let data = primary.readGenericPassword(service: service),
           ClaudeKeychain.parseCredentials(fromData: data) != nil {
            return data
        }
        return secondary.readGenericPassword(service: service)
    }
}

/// Reads and parses an account's stored credentials, wiring the service-name
/// computation to the injected Keychain backend.
public struct KeychainCredentialsReader: Sendable {
    private let keychain: KeychainReading

    /// Defaults to the security(1) read path with the Security-framework read as
    /// fallback (#120). The fallback keeps behaviour no worse than before if
    /// `/usr/bin/security` is unavailable or an item lacks the `apple-tool:`
    /// partition — in that case we land back on today's `SecItemCopyMatching`,
    /// prompt and all, rather than failing to read at all.
    public init(
        keychain: KeychainReading = FallbackKeychainReader(
            primary: SecurityCLIKeychainReader(), secondary: SystemKeychainReader())
    ) {
        self.keychain = keychain
    }

    public func credentials(for account: DiscoveredAccount) -> StoredCredentials? {
        let service = ClaudeKeychain.serviceName(
            forConfigDir: account.configDir, isDefault: account.isDefault)
        guard let data = keychain.readGenericPassword(service: service) else { return nil }
        return ClaudeKeychain.parseCredentials(fromData: data)
    }
}
