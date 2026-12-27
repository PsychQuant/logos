import Testing
import Foundation
import LogosAccounts
import LogoSwitch
@testable import Logos

@Suite("AdvancedSettings", .serialized)
@MainActor
struct AdvancedSettingsTests {

    @Test("defaults")
    func defaults() {
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: tempDir()))
        #expect(s.claudePathOverride == nil)
        #expect(s.logLevel == .info)
    }

    @Test("override persists")
    func overridePersists() throws {
        let dir = tempDir()
        let p = SettingsPersistence(directory: dir)
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let s1 = AdvancedSettings(persistence: p)
        s1.claudePathOverride = "/opt/homebrew/bin/claude"
        s1.logLevel = .debug

        let s2 = AdvancedSettings(persistence: p)
        #expect(s2.claudePathOverride == "/opt/homebrew/bin/claude")
        #expect(s2.logLevel == .debug)
    }

    @Test("empty string treated as nil")
    func emptyAsNil() {
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: tempDir()))
        s.claudePathOverride = ""
        #expect(s.claudePathOverride == nil)
    }

    @Test("dangerous mode defaults off; claudeExtraArgs empty")
    func dangerousModeDefaultsOff() {
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: tempDir()))
        #expect(s.dangerouslySkipPermissions == false)
        #expect(s.claudeExtraArgs == [])
    }

    @Test("dangerous mode maps to the launch flag")
    func dangerousModeMapsToFlag() {
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: tempDir()))
        s.dangerouslySkipPermissions = true
        #expect(s.claudeExtraArgs == ["--dangerously-skip-permissions"])
    }

    @Test("dangerous mode persists across reload")
    func dangerousModePersists() {
        let dir = tempDir()
        let p = SettingsPersistence(directory: dir)
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let s1 = AdvancedSettings(persistence: p)
        s1.dangerouslySkipPermissions = true

        let s2 = AdvancedSettings(persistence: p)
        #expect(s2.dangerouslySkipPermissions == true)
        #expect(s2.claudeExtraArgs == ["--dangerously-skip-permissions"])
    }

    @Test("legacy advanced.json without the field loads without resetting other settings")
    func legacyJSONBackCompat() throws {
        let dir = tempDir()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }

        // A pre-existing advanced.json from before the dangerous-mode field was added.
        let legacy = #"{"claudePathOverride":"/opt/homebrew/bin/claude","logLevel":"debug"}"#
        try legacy.data(using: .utf8)!.write(to: URL(fileURLWithPath: "\(dir)/advanced.json"))

        let s = AdvancedSettings(persistence: SettingsPersistence(directory: dir))
        // Existing fields survive — the missing new field must NOT fail the decode
        // (which would reset ALL advanced settings, losing claudePathOverride).
        #expect(s.claudePathOverride == "/opt/homebrew/bin/claude")
        #expect(s.logLevel == .debug)
        // New field defaults to false.
        #expect(s.dangerouslySkipPermissions == false)
    }

    // MARK: - Gateway (spec 2026-07-31)

    @Test("gateway defaults: enabled, auto-detect command")
    func gatewayDefaults() {
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: tempDir()))
        #expect(s.gatewayEnabled == true)
        #expect(s.gatewayCommand == nil)
    }

    @Test("gateway command persists as argv")
    func gatewayCommandPersists() {
        let dir = tempDir()
        let p = SettingsPersistence(directory: dir)
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let s1 = AdvancedSettings(persistence: p)
        // A path containing a space proves argv storage: a shell-string field would
        // need quoting here and would word-split on read.
        s1.gatewayCommand = ["/usr/bin/env", "python3", "/tmp/my proxy.py"]
        s1.gatewayEnabled = false

        let s2 = AdvancedSettings(persistence: p)
        #expect(s2.gatewayCommand == ["/usr/bin/env", "python3", "/tmp/my proxy.py"])
        #expect(s2.gatewayEnabled == false)
    }

    @Test("an empty or all-blank gateway command is treated as nil")
    func emptyGatewayCommandAsNil() {
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: tempDir()))
        s.gatewayCommand = []
        #expect(s.gatewayCommand == nil)
        s.gatewayCommand = ["", ""]
        #expect(s.gatewayCommand == nil)
    }

    /// A pre-gateway advanced.json must still decode. A non-optional field in the
    /// DTO would fail the decode and reset EVERY advanced setting.
    @Test("legacy advanced.json without gateway fields still decodes")
    func legacyDecodeKeepsOtherSettings() throws {
        let dir = tempDir()
        try FileManager.default.createDirectory(
            atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let legacy = #"{"claudePathOverride":"/opt/homebrew/bin/claude","logLevel":"debug"}"#
        try Data(legacy.utf8).write(to: URL(fileURLWithPath: dir + "/advanced.json"))

        let s = AdvancedSettings(persistence: SettingsPersistence(directory: dir))
        #expect(s.claudePathOverride == "/opt/homebrew/bin/claude")
        #expect(s.logLevel == .debug)
        #expect(s.gatewayEnabled == true)
        #expect(s.gatewayCommand == nil)
    }

    // MARK: - Extra arguments (#130)

    // spectra-scenario: claude-launch-arguments / Saved list that cannot be read / other settings are kept
    @Test("other settings are kept")
    func unreadableList() throws {
        let directory = tempDir()
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try #"{"gatewayEnabled": false, "logLevel": "debug", "extraArguments": "--verbose"}"#
            .write(toFile: directory + "/advanced.json", atomically: true, encoding: .utf8)
        let settings = AdvancedSettings(persistence: SettingsPersistence(directory: directory))
        #expect(!settings.gatewayEnabled)
        #expect(settings.logLevel == .debug)
        #expect(settings.extraArguments.isEmpty)
    }

    // spectra-scenario: claude-launch-arguments / Extra arguments at launch / arguments with and without the bypass switch
    @Test("arguments with and without the bypass switch", arguments: [
        (bypass: false, saved: ["--model", "opus"], passed: ["--model", "opus"]),
        (true, ["--model", "opus"], ["--dangerously-skip-permissions", "--model", "opus"]),
        (false, [], [])
    ])
    func extraArguments(_ row: (bypass: Bool, saved: [String], passed: [String])) {
        let p = SettingsPersistence(directory: tempDir())
        let s = AdvancedSettings(persistence: p)
        s.dangerouslySkipPermissions = row.bypass
        s.extraArguments = row.saved
        #expect(s.claudeExtraArgs == row.passed)

        // The next launch, up to the call that starts the process.
        let terminal = FakeTerminal(), saved = AdvancedSettings(persistence: p)
        let launch = SessionLaunch(continuing: nil, newID: "1", saved: saved.claudeExtraArgs)
        let process = PaneProcess(
            config: saved.processConfig(
                executablePath: "/bin/claude", account: nil,
                arguments: launch.arguments, workingDirectory: nil,
                baseEnvironment: [:], gatewayBaseURL: nil),
            terminal: terminal,
            engine: AutoHandleEngine(rules: [], persistence: nil),
            accounts: AccountManager(
                registry: AccountRegistry(indexFileURL: URL(fileURLWithPath: tempDir() + "/index.json")),
                store: InMemoryActiveAccountStore()),
            sessionState: TerminalSessionState(),
            isHostedUnitTesting: false)
        #expect(process.start() == .started)
        #expect(terminal.started?.arguments
            == ["--session-id", "1", "--settings", ConversationReports.settings] + row.passed)
    }

    // spectra-scenario: claude-launch-arguments / Arguments shown in Settings / lines and arguments
    @Test("lines and arguments", arguments: [
        (["--name", "", "--verbose"], "--name\n\"\"\n--verbose"),
        (["--name", "a b"], "--name\na b"),
        (["\"\"", ""], "\"\\\"\\\"\"\n\"\""),
        (["two\nlines", "\"", #"\"#], "\"two\\nlines\"\n\"\\\"\"\n\\"),
        ([], "")
    ])
    func lines(arguments: [String], text: String) {
        #expect(ArgumentLines.text(for: arguments) == text)
        #expect(ArgumentLines.arguments(in: text) == arguments)
        #expect(ArgumentLines.arguments(in: text + "\n") == arguments)
    }

    // spectra-scenario: claude-launch-arguments / Bypass flag among the saved arguments / bypass spelled three ways
    @Test("bypass spelled three ways")
    func bypassIsNotAnExtraArgument() throws {
        let p = SettingsPersistence(directory: tempDir())
        let s = AdvancedSettings(persistence: p)
        s.extraArguments = [
            "--dangerously-skip-permissions", "--permission-mode", "bypassPermissions",
            "--permission-mode=bypassPermissions", "--verbose"
        ]
        #expect(s.extraArguments == ["--verbose"])
        #expect(!s.dangerouslySkipPermissions)
        #expect(s.claudeExtraArgs == ["--verbose"])
        struct File: Decodable { let extraArguments: [String] }
        let file: File? = try p.load(from: "advanced.json")
        #expect(file?.extraArguments == ["--verbose"])
    }

    // spectra-scenario: claude-launch-arguments / Bypass flag among the saved arguments / removal brings two parts together
    @Test("removal brings two parts together")
    func bypassMadeByRemoval() {
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: tempDir()))
        s.extraArguments = [
            "--permission-mode", "--dangerously-skip-permissions", "bypassPermissions", "--verbose"
        ]
        #expect(s.extraArguments == ["--verbose"])
    }

    /// The setter is not the only way in: the file can be edited by hand.
    @Test("a bypass flag in the saved file is not passed on")
    func bypassInTheFile() throws {
        let dir = tempDir()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let json = #"{"logLevel":"info","extraArguments":["--dangerously-skip-permissions","--verbose"]}"#
        try Data(json.utf8).write(to: URL(fileURLWithPath: dir + "/advanced.json"))
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: dir))
        #expect(s.claudeExtraArgs == ["--verbose"])
    }

    @Test("another permission mode stays an ordinary argument")
    func otherPermissionModes() {
        let s = AdvancedSettings(persistence: SettingsPersistence(directory: tempDir()))
        s.extraArguments = ["--permission-mode", "plan"]
        #expect(s.claudeExtraArgs == ["--permission-mode", "plan"])
    }

    private func tempDir() -> String {
        NSTemporaryDirectory() + "logos-as-\(UUID().uuidString)"
    }
}
