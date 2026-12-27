import Foundation
import Testing

/// Package-wide red-line scope guard (merge-multistats-into-logos, task 4.1/4.2).
///
/// The original `RedLineAuditTests` (untouched) keeps LogoSwitch structurally
/// incapable of credential access. With the MultiStats merge, the isolation
/// story widens from "this repo never touches credentials" to "credential
/// READS exist in exactly one audited, structurally read-only target" — and
/// that is only durable as tests:
///
/// - **Scope** ("Security framework usage is confined to the audited usage
///   target"): the same forbidden-token scan applies to `Sources/LogosAccounts`
///   ("The registry target is structurally credential-free") and
///   `Sources/Logos` and `Sources/LogosBar` (both apps stay credential-free). A
///   package-wide scan proves `import Security` appears only under
///   `Sources/LogosUsage`.
/// - **Read-only** ("Keychain writes are structurally forbidden
///   package-wide"): no `SecItemAdd`/`SecItemUpdate`/`SecItemDelete` token in
///   compiled code of ANY target — including LogosUsage itself.
///
/// ## #120 amendment — permitted call shapes in the audited target
///
/// LogosUsage's permitted call shapes are now `SecItemCopyMatching` **and** the
/// read-only `security find-generic-password`. Previously this comment said
/// `SecItemCopyMatching` was the only one, and `RedLineAuditTests` calls the
/// `/usr/bin/security` shell-out "better-agent-terminal's anti-pattern".
///
/// It was widened deliberately, not by accident: macOS gates keychain reads on
/// both the item's ACL **and** its `partition_id` list, and claude's credential
/// write resets that partition to `apple-tool:` — so a `SecItemCopyMatching` read
/// prompts for the login password forever, however many times the user grants
/// 永遠允許. `/usr/bin/security` is inside `apple-tool:`, so reading through it
/// is silent and stays silent across claude's rewrites.
///
/// The amendment **tightens as it loosens**. Note that the fix would have passed
/// this file untouched — the shell-out tokens below are only scanned against
/// `credentialFreeTargets`, never against LogosUsage — so shipping it silently
/// was available and rejected. In exchange for the read form, the security(1)
/// **write** forms are now banned package-wide; they never were before.
@Suite struct RedLineScopeTests {

    /// Same attack-form list the LogoSwitch red line uses. Scanned against
    /// `credentialFreeTargets` only — LogosUsage is permitted `SecItem` and, since
    /// #120, the security(1) *read* form. Its write forms are barred separately
    /// by `securityWriteForms`, which IS package-wide.
    static let forbidden = [
        "import Security",
        "SecItem",
        "find-generic-password",
        "add-generic-password",
        "/usr/bin/security",
    ]

    /// Keychain WRITE forms — forbidden everywhere, including LogosUsage.
    static let writeTokens = ["SecItemAdd", "SecItemUpdate", "SecItemDelete"]

    /// security(1) WRITE subcommands — forbidden everywhere, including LogosUsage
    /// (#120). The framework-level `writeTokens` above never covered the CLI
    /// equivalents, so before this change `security add-generic-password` in any
    /// target would have passed a suite that claims the package is "structurally
    /// read-only against the Keychain".
    ///
    /// `set-generic-password-partition-list` matters most: it is precisely the
    /// "just re-add our team id" shortcut #120 considered and rejected — it is a
    /// write against another program's keychain item, and it isn't durable anyway
    /// because claude's next credential write strips it again.
    static let securityWriteForms = [
        "add-generic-password",
        "delete-generic-password",
        "set-generic-password-partition-list",
        "set-internet-password-partition-list",
        "set-key-partition-list",
    ]

    /// Targets that must remain structurally credential-free. (`Sources/MultiStats` was
    /// retired in #92 — the red line now covers the registry layer + the app.)
    static let credentialFreeTargets = ["Sources/LogosAccounts", "Sources/Logos", "Sources/LogosBar"]

    /// The switcher shares quota math with LogosUsage. Its only data source is cswap.
    static func forbiddenAccess(in target: String, source: String) -> [String] {
        let liveReaders = [
            "ClaudeKeychain", "KeychainReader", "KeychainCredentialsReader",
            "UsageClient", "LiveUsageFetcher", "AccountUsageModel", "RegistryUsageModel",
            "AccountsModel", "URLSession", ".credentials.json",
        ]
        let tokens = target == "Sources/LogosBar" ? forbidden + liveReaders : forbidden
        return forbiddenTokens(tokens, appearingIn: source)
    }

    /// The single target permitted to import Security.
    static let auditedUsageTarget = "Sources/LogosUsage"

    // spectra-scenario: account-credential-isolation / Source audit has a failing control
    @Test func switcherAuditRejectsDirectOrIndirectCredentialAccess() {
        let target = "Sources/LogosBar"
        #expect(Self.credentialFreeTargets.contains(target))
        let fixture = """
        import Security
        let result = SecItemCopyMatching(query, nil)
        let reader = KeychainCredentialsReader()
        let client = LiveUsageFetcher()
        """
        let hits = Self.forbiddenAccess(in: target, source: fixture)
        #expect(Set(hits) == ["import Security", "SecItem", "KeychainCredentialsReader", "LiveUsageFetcher"])
    }

    @Test func credentialFreeTargetsContainNoCredentialAccess() throws {
        for target in Self.credentialFreeTargets {
            let dir = Self.repoRoot().appendingPathComponent(target, isDirectory: true)
            let files = try Self.swiftFiles(in: dir)
            #expect(!files.isEmpty, "expected at least one .swift file under \(dir.path)")
            for file in files {
                let hits = Self.forbiddenAccess(in: target, source: try String(contentsOf: file, encoding: .utf8))
                #expect(hits.isEmpty, "RED-LINE VIOLATION: \(target)/\(file.lastPathComponent) contains \(hits)")
            }
        }
    }

    @Test func securityImportAppearsOnlyUnderLogosUsage() throws {
        let sourcesRoot = Self.repoRoot().appendingPathComponent("Sources", isDirectory: true)
        let usagePrefix = Self.repoRoot().appendingPathComponent(Self.auditedUsageTarget, isDirectory: true).path
        var importersOutsideUsage: [String] = []
        var usageImportsSecurity = false

        for file in try Self.swiftFiles(in: sourcesRoot) {
            let code = Self.strippingComments(try String(contentsOf: file, encoding: .utf8))
            guard code.contains("import Security") else { continue }
            if file.path.hasPrefix(usagePrefix) {
                usageImportsSecurity = true
            } else {
                importersOutsideUsage.append(file.path)
            }
        }

        #expect(
            importersOutsideUsage.isEmpty,
            "RED-LINE VIOLATION: Security imported outside \(Self.auditedUsageTarget): \(importersOutsideUsage)"
        )
        // The fence is meaningful only while the audited target actually holds
        // the keychain read — if this flips, the scan is scanning the wrong place.
        #expect(usageImportsSecurity, "expected \(Self.auditedUsageTarget) to be the live Security importer")
    }

    // spectra-scenario: account-credential-isolation / Plain-terminal claude is unaffected
    // spectra-scenario: account-credential-isolation / Usage refresh leaves the bare entry untouched
    @Test func keychainWritesAreForbiddenPackageWide() throws {
        let sourcesRoot = Self.repoRoot().appendingPathComponent("Sources", isDirectory: true)
        for file in try Self.swiftFiles(in: sourcesRoot) {
            let code = Self.strippingComments(try String(contentsOf: file, encoding: .utf8))
            for token in Self.writeTokens {
                #expect(
                    !code.contains(token),
                    "RED-LINE VIOLATION: \(file.lastPathComponent) contains '\(token)' — the package is structurally read-only against the Keychain."
                )
            }
        }
    }

    @Test func securityWriteFormsAreForbiddenPackageWide() throws {
        let sourcesRoot = Self.repoRoot().appendingPathComponent("Sources", isDirectory: true)
        var scanned = 0
        for file in try Self.swiftFiles(in: sourcesRoot) {
            scanned += 1
            let hits = Self.forbiddenTokens(
                Self.securityWriteForms, appearingIn: try String(contentsOf: file, encoding: .utf8))
            #expect(
                hits.isEmpty,
                "RED-LINE VIOLATION: \(file.lastPathComponent) contains \(hits) — security(1) may be used for reads only; writes against claude's keychain items are barred (#120)."
            )
        }
        // Canary: an all-clear from a guard that scanned nothing is indistinguishable
        // from an all-clear from a guard that works. That IS the #66/#76 failure mode
        // this family keeps repeating — a passing guard pointed at the wrong surface.
        #expect(scanned > 0, "package-wide scan reached zero files — the guard is vacuous, not clean")
    }

    /// This guard family has been bypassed twice by scanning a surface the risk had
    /// moved off (#66 `project.yml`, #76 `targetTemplates`). So prove the predicate
    /// actually fires on a violation rather than trusting an all-clear that could
    /// equally mean "scanned nothing".
    @Test func securityWriteFormGuardRejectsAViolatingFixture() {
        // The token must appear contiguously, exactly as it would in a real
        // violation. Safe to write literally here: the package-wide scan above
        // walks Sources/ only, which is also why `forbidden` can list these
        // same strings a few lines up without tripping itself.
        let violating = """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["set-generic-password-partition-list", "-S", "apple-tool:,teamid:ABC"]
        """
        #expect(
            Self.forbiddenTokens(Self.securityWriteForms, appearingIn: violating)
                == ["set-generic-password-partition-list"],
            "the package-wide security(1) write-form guard must flag a partition-list write"
        )
    }

    /// Negative control: the read form #120 permits must NOT be caught by the write
    /// guard, or the guard would forbid the very fix it was amended for.
    @Test func securityWriteFormGuardAllowsTheReadForm() {
        let permitted = #"run(["find-generic-password", "-s", service, "-w"])"#
        #expect(Self.forbiddenTokens(Self.securityWriteForms, appearingIn: permitted).isEmpty)
    }

    /// Comment-stripped token scan, factored out so the fixture tests above can
    /// exercise the same predicate the filesystem scans use.
    static func forbiddenTokens(_ tokens: [String], appearingIn source: String) -> [String] {
        let code = strippingComments(source)
        return tokens.filter { code.contains($0) }
    }

    // MARK: - helpers (same shapes as RedLineAuditTests)

    /// `<repo>`, derived from this test file's location:
    /// …/Tests/LogoSwitchTests/RedLineScopeTests.swift → up 3 → repo root.
    static func repoRoot(file: StaticString = #filePath) -> URL {
        URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()   // LogoSwitchTests/
            .deletingLastPathComponent()   // Tests/
            .deletingLastPathComponent()   // repo root
    }

    static func swiftFiles(in dir: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: dir, includingPropertiesForKeys: nil
        ) else { return [] }
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// Removes `/* … */` block comments and full-line `//` / `///` comments.
    /// String literals are preserved, so a `/usr/bin/security` literal or a
    /// `find-generic-password` argument is still caught.
    static func strippingComments(_ source: String) -> String {
        var s = source
        if let re = try? NSRegularExpression(pattern: "/\\*.*?\\*/", options: [.dotMatchesLineSeparators]) {
            s = re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
        }
        return s
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }
}
