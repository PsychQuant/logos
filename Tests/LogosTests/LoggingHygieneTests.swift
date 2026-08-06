import Testing
import Foundation

/// Guards PsychQuant/logos#22: all diagnostic logging in `Sources/Logos` goes
/// through `os.Logger` (via the `Log` factory), never `NSLog` / `print`.
/// `print`'s stdout vanishes for a GUI app; `NSLog` has no subsystem/category so
/// `log stream` predicates can't filter it. This source-scan keeps the invariant
/// from regressing.
@Suite("LoggingHygiene")
struct LoggingHygieneTests {

    @Test("no diagnostic NSLog/print/os_log/debugPrint in Sources/Logos (use Log.<category> os.Logger)")
    func noDiagnosticLoggingEscapeHatches() throws {
        let sourcesDir = Self.repoRoot()
            .appendingPathComponent("Sources")
            .appendingPathComponent("Logos")

        guard let enumerator = FileManager.default.enumerator(
            at: sourcesDir, includingPropertiesForKeys: nil
        ) else {
            Issue.record("could not enumerate \(sourcesDir.path)")
            return
        }

        // Diagnostic-logging escape hatches to forbid. The bare `print(` regex
        // excludes a leading identifier char or `.` so method calls (`foo.print(`,
        // `_printChanges(`) don't false-positive — but that same exclusion lets the
        // fully-qualified free function `Swift.print(` slip through, so it (plus the
        // `os_log(` C API and `debugPrint(`, which the lowercase-`print(` regex
        // never matches) get explicit literal checks. PsychQuant/logos#22 verify
        // (Devil's Advocate) proved `Swift.print(` evaded the original guard.
        //
        // Known limitation: the full-line `//` skip handles only leading-comment
        // lines, not trailing inline comments or string literals — a benign
        // `// print(` could false-positive. No such line exists in Sources/Logos
        // today; if one appears, prefer rewording over weakening this guard.
        let printRegex = #"(^|[^A-Za-z0-9_.])print\("#
        let literalForbidden = ["NSLog(", "os_log(", "debugPrint(", "Swift.print("]
        var offenders: [String] = []

        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            for (idx, rawLine) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let line = String(rawLine)
                if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                let hit: String? = literalForbidden.first(where: { line.contains($0) })
                    ?? (line.range(of: printRegex, options: .regularExpression) != nil ? "print(" : nil)
                if let hit {
                    offenders.append("\(url.lastPathComponent):\(idx + 1): [\(hit)] \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
        }

        #expect(
            offenders.isEmpty,
            "diagnostic NSLog/print/os_log/debugPrint found — use Log.<category> (os.Logger) instead:\n\(offenders.joined(separator: "\n"))"
        )
    }

    // MARK: - #120: the credential read path must not log

    /// The security(1) read path holds a decrypted OAuth token in memory, so the
    /// file implementing it must contain **no logging construct at all**. That is a
    /// stronger and far less brittle invariant than trying to detect whether a
    /// given log statement happens to interpolate the secret.
    ///
    /// Deliberately narrow: this scans the one credential-carrying file, not all of
    /// `Sources/LogosUsage`. The hygiene guard has only ever scanned `Sources/Logos`
    /// — widening it to cover the credential-handling target as a whole is #123.
    @Test("the credential read path carries no logging construct (#120)")
    func credentialReadPathDoesNotLog() throws {
        // Locate the credential reader by CONTENT, not by filename. Pinning a
        // hard-coded path means extracting or renaming the type silently un-guards
        // it — the guard would keep passing while covering nothing.
        let usageDir = Self.repoRoot()
            .appendingPathComponent("Sources")
            .appendingPathComponent("LogosUsage")
        guard let enumerator = FileManager.default.enumerator(at: usageDir, includingPropertiesForKeys: nil) else {
            Issue.record("could not enumerate \(usageDir.path)")
            return
        }

        var scanned: [String] = []
        var offenders: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard text.contains("struct SecurityCLIKeychainReader")
                    || text.contains("struct FallbackKeychainReader")
                    || text.contains("struct KeychainCredentialsReader") else { continue }
            scanned.append(url.lastPathComponent)
            offenders += Self.loggingOffenders(in: text).map { "\(url.lastPathComponent):\($0)" }
        }

        #expect(!scanned.isEmpty, "found no file declaring the credential readers — guard is scanning nothing")
        #expect(
            offenders.isEmpty,
            "the credential read path handles decrypted tokens and must not log:\n\(offenders.joined(separator: "\n"))"
        )
    }

    /// Proves the scan above can actually fail. An all-clear from a guard that never
    /// fires is indistinguishable from an all-clear from a guard that works.
    @Test("the credential-read-path logging guard rejects a violating fixture (#120)")
    func credentialLoggingGuardRejectsViolatingFixture() {
        let violating = """
        let creds = parse(data)
        Self.log.notice("read token \\(creds.accessToken)")
        """
        #expect(!Self.loggingOffenders(in: violating).isEmpty)
    }

    /// Negative control: the real read path's shapes must not be swept up.
    @Test("the credential-read-path logging guard allows non-logging code (#120)")
    func credentialLoggingGuardAllowsCleanCode() {
        let clean = #"guard let result = run(["find-generic-password", "-s", service, "-w"]) else { return nil }"#
        #expect(Self.loggingOffenders(in: clean).isEmpty)
    }

    /// Any construct that could emit a value to a log sink. Shared by the file scan
    /// and the fixture tests so both exercise the same predicate.
    static func loggingOffenders(in source: String) -> [String] {
        let forbidden = [
            "Logger(", "os_log(", "NSLog(", "print(", "debugPrint(",
            ".notice(", ".debug(", ".error(", ".warning(", ".fault(", ".info(", ".log(",
        ]
        var offenders: [String] = []
        for (idx, rawLine) in source.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let line = String(rawLine)
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
            if let hit = forbidden.first(where: { line.contains($0) }) {
                offenders.append("\(idx + 1): [\(hit)] \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        return offenders
    }

    /// `#filePath` = <repo>/Tests/LogosTests/LoggingHygieneTests.swift
    private static func repoRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // LogosTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // <repo>
    }
}
