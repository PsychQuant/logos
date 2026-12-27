import Foundation
import Testing
@testable import LogosOrcaImport

@Suite("Orca settings")
struct OrcaSettingsTests {

    // MARK: - Two sources

    // spectra-scenario: orca-settings-import / Setting present in both sources / precedence and older names
    @Test("precedence and older names")
    func precedence() throws {
        let fixture = try OrcaFixture().write(settings: """
            {"terminalFontSize": 12, "terminalLineHeight": 1, "terminalCursorBlink": true}
            """)
        try fixture.writeSettingsFile("""
            {
              // my font
              "terminal.fontSize": 16,
              "terminalFontSize": 20,
              "terminalLineHeight": 1.4,
              "agentCmdOverrides": {"claude": "/tmp/other"},
            }
            """)
        let settings = try fixture.read()
        #expect(settings.fontSize == 16)
        #expect(settings.lineHeight == 1.4)
        #expect(settings.cursorBlinks == true)
        #expect(settings.program == nil)
        #expect(settings.arguments == nil)
    }

    @Test("a usable older name replaces an unusable published one")
    func usableOlderName() throws {
        let fixture = try OrcaFixture().write()
        try fixture.writeSettingsFile(#"{"terminal.fontSize": "big", "terminalFontSize": 20}"#)
        #expect(try fixture.read().fontSize == 20)
    }

    @Test("an unusable value in the file is reported, not replaced by the database")
    func unusableFileValue() throws {
        let fixture = try OrcaFixture().write(settings: #"{"terminalFontSize": 12}"#)
        try fixture.writeSettingsFile(#"{"terminal.fontSize": 500}"#)
        let settings = try fixture.read()
        #expect(settings.fontSize == nil)
        #expect(settings.notImported == [.init(name: "terminalFontSize", reason: .invalidValue)])
    }

    // spectra-scenario: orca-settings-import / Settings file with a syntax error / unterminated object
    @Test("unterminated object")
    func brokenFile() throws {
        let fixture = try OrcaFixture().write()
        try fixture.writeSettingsFile(#"{"terminal.fontSize": 16"#)
        #expect(throws: OrcaImportError.unreadableSettingsFile) { try fixture.read() }
    }

    @Test("a settings file that is not an object")
    func listFile() throws {
        let fixture = try OrcaFixture().write()
        try fixture.writeSettingsFile("[1]")
        #expect(throws: OrcaImportError.unreadableSettingsFile) { try fixture.read() }
    }

    // spectra-scenario: orca-settings-import / Unusual settings files / font size by settings file
    @Test("font size by settings file", arguments: [
        ("\n", 12.0),
        ("{}", 12),
        (#"{"terminal.fontSize": 900, "terminalFontSize": 20}"#, 20),
        (#"{"terminal.fontSize": null}"#, 12)
    ])
    func unusualFiles(text: String, size: Double) throws {
        let fixture = try OrcaFixture().write(settings: #"{"terminalFontSize": 12}"#)
        try fixture.writeSettingsFile(text)
        let settings = try fixture.read()
        #expect(settings.fontSize == size)
        #expect(settings.notImported.isEmpty)
    }

    // MARK: - Values

    // spectra-scenario: orca-settings-import / Values outside their range / accepted and refused values
    @Test("accepted and refused values", arguments: [
        ("terminalFontSize", "4", true),
        ("terminalFontSize", "101", false),
        ("terminalFontSize", #""14""#, false),
        ("terminalFontSize", "true", false),
        ("terminalLineHeight", "0.5", true),
        ("terminalCursorOpacity", "1.1", false),
        ("terminalCursorStyle", #""beam""#, false),
        ("terminalScrollbackRows", "1000000", true),
        ("terminalScrollbackRows", "1.9", false),
        ("terminalColorOverridesSplit", "3", false),
        ("agentCmdOverrides", "3", false),
        ("terminalPaddingX", "-1", false),
        ("theme", #""system""#, true)
    ])
    func values(name: String, json: String, isImported: Bool) throws {
        let settings = try OrcaFixture().write(settings: "{\"\(name)\": \(json)}").read()
        #expect(settings.notImported == (isImported ? [] : [.init(name: name, reason: .invalidValue)]))
        #expect(settings == OrcaSettings(notImported: settings.notImported) ? !isImported : isImported)
    }

    @Test("every imported setting lands in its own field")
    func everyField() throws {
        let settings = try OrcaFixture().write(settings: """
            {"theme": "light", "terminalFontSize": 15, "terminalFontWeight": 500,
             "terminalFontFamily": "\\"JetBrains Mono\\", 'Fira, Code', Menlo,, monospace",
             "terminalLineHeight": 1.25, "terminalCursorStyle": "underline",
             "terminalCursorBlink": false, "terminalCursorOpacity": 0.5,
             "terminalUseSeparateLightTheme": true, "terminalPaddingX": 3, "terminalPaddingY": 5,
             "terminalScrollbackRows": 9000, "terminalMacOptionAsAlt": "false"}
            """).read()
        #expect(settings.theme == .light)
        #expect(settings.fontSize == 15)
        #expect(settings.fontWeight == 500)
        #expect(settings.fontFamilies == ["JetBrains Mono", "Fira, Code", "Menlo", "monospace"])
        #expect(settings.lineHeight == 1.25)
        #expect(settings.cursorStyle == .underline)
        #expect(settings.cursorBlinks == false)
        #expect(settings.cursorOpacity == 0.5)
        #expect(settings.usesSeparateLightPalette == true)
        #expect(settings.paddingX == 3)
        #expect(settings.paddingY == 5)
        #expect(settings.scrollbackRows == 9000)
        #expect(settings.optionKey == .characters)
        #expect(settings.notImported.isEmpty)
    }

    @Test("Option key values", arguments: [
        ("auto", OrcaSettings.OptionKey.automatic), ("true", .meta), ("false", .characters)
    ])
    func optionKey(value: String, expected: OrcaSettings.OptionKey) throws {
        let settings = try OrcaFixture().write(settings: "{\"terminalMacOptionAsAlt\": \"\(value)\"}").read()
        #expect(settings.optionKey == expected)
    }

    // spectra-scenario: orca-settings-import / Settings the terminal cannot honor / bold weight and one-sided Option
    @Test("bold weight and one-sided Option")
    func noCounterpart() throws {
        let settings = try OrcaFixture().write(settings: """
            {"terminalFontWeightBold": 700, "terminalMacOptionAsAlt": "left"}
            """).read()
        #expect(settings.optionKey == nil)
        #expect(settings.notImported == [
            .init(name: "terminalFontWeightBold", reason: .noSeparateBoldWeight),
            .init(name: "terminalMacOptionAsAlt", reason: .oneSidedOption)
        ])
    }

    // MARK: - Secrets

    // spectra-scenario: orca-settings-import / Secrets beside ordinary settings / marker strings stay out
    @Test("marker strings stay out")
    func secrets() throws {
        let marker = "MARKER-7f3a"
        let json = """
            {"terminalFontSize": 12, "opencodeSessionCookie": "\(marker)",
             "agentDefaultEnv": {"claude": {"TOKEN": "\(marker)"}},
             "agentCmdOverrides": {"codex": "\(marker)", "claude": "FOO=\(marker) claude"},
             "agentDefaultArgs": {"claude": "--model $\(marker)"}}
            """
        let settings = try OrcaFixture().write(settings: json).read()
        #expect(!String(reflecting: settings).contains(marker))
        #expect(!settings.notImported.map { $0.reason.description }.joined().contains(marker))
        #expect(settings.otherSettings.isEmpty)
        for name in ["agentDefaultEnv", "opencodeSessionCookie"] {
            #expect(settings.notImported.contains(.init(name: name, reason: .holdsSecrets)))
        }

        let broken = try OrcaFixture().write(settings: json + "x")
        let error = #expect(throws: OrcaImportError.self) { try broken.read() }
        #expect(!String(reflecting: error).contains(marker))
        let message = try #require(error).localizedDescription
        #expect(!message.contains(marker))
    }

    // spectra-scenario: orca-settings-import / Secrets beside ordinary settings / values of another type
    @Test("values of another type")
    func valuesOfAnotherType() throws {
        let marker = "MARKER"
        let fixture = try OrcaFixture().write(settings: """
            {"terminalFontSize": {"token": "\(marker)"}, "terminalLineHeight": "\(marker)",
             "terminalColorOverrides": {"background": {"token": "\(marker)"}, "note": "\(marker)"},
             "terminalCustomThemes": [{"id": "manual:a", "token": "\(marker)", "terminal": {"red": ["\(marker)"]}}],
             "agentCmdOverrides": ["\(marker)"], "terminalFontWeightBold": 712}
            """, projects: """
            [{"path": "/work/a", "connectionId": "\(marker)"}, {"path": "/\(marker)", "displayName": "\(marker)", "hiddenAt": 5}]
            """)
        try fixture.writeSettingsFile(#"{"terminal.fontSize": {"token": "MARKER"}, "terminal.paddingX": "MARKER"}"#)

        let stored = try OrcaProfileDatabase(url: fixture.database).read { try OrcaStoredSettings($0) }
        #expect(!String(reflecting: stored).contains(marker))
        #expect(!String(reflecting: stored).contains("712"))
        let file = try OrcaSettingsFile(contentsOf: fixture.home.appending(path: ".orca/settings.json"))
        #expect(!String(reflecting: file).contains(marker))
        #expect(try Set(fixture.read().notImported) == [
            .init(name: "terminalFontSize", reason: .invalidValue),
            .init(name: "terminalLineHeight", reason: .invalidValue),
            .init(name: "terminalPaddingX", reason: .invalidValue),
            .init(name: "terminalColorOverrides", reason: .invalidColors(1)),
            .init(name: "agentCmdOverrides", reason: .invalidValue),
            .init(name: "terminalFontWeightBold", reason: .noSeparateBoldWeight),
            .init(name: "repos", reason: .remoteProjects(1)),
            .init(name: "repos", reason: .hiddenProjects(1))
        ])
    }

    // spectra-scenario: orca-settings-import / Setting only in the settings file / names in the report
    @Test("names in the report")
    func namesInTheFile() throws {
        let fixture = try OrcaFixture().write(settings: #"{"minimap": true}"#)
        try fixture.writeSettingsFile("""
            {"editor.minimap": true, "some.token": "MARKER", "agentCmdOverrides": {"claude": "x"}, "repos": []}
            """)
        let settings = try fixture.read()
        #expect(settings.otherSettings == ["editor.minimap", "minimap"])
        #expect(Set(settings.notImported) == [
            .init(name: "some.token", reason: .holdsSecrets),
            .init(name: "agentCmdOverrides", reason: .notFromFile),
            .init(name: "repos", reason: .notFromFile)
        ])
        #expect(!String(reflecting: settings).contains("MARKER"))
    }

    @Test("the bold weight in the settings file has to be a number", arguments: [
        ("true", NotImported.Reason.invalidValue), ("700", .noSeparateBoldWeight)
    ])
    func boldWeightInTheFile(value: String, reason: NotImported.Reason) throws {
        let fixture = try OrcaFixture().write()
        try fixture.writeSettingsFile("{\"terminal.boldFontWeight\": \(value)}")
        #expect(try fixture.read().notImported == [.init(name: "terminalFontWeightBold", reason: reason)])
    }

    @Test("entries for claude that are not text are reported and stay in the database")
    func claudeEntryOfAnotherType() throws {
        let fixture = try OrcaFixture().write(settings: """
            {"agentCmdOverrides": {"claude": {"token": "MARKER"}}, "agentDefaultArgs": {"claude": 3}}
            """)
        let stored = try OrcaProfileDatabase(url: fixture.database).read { try OrcaStoredSettings($0) }
        #expect(!String(reflecting: stored).contains("MARKER"))
        #expect(try fixture.read().notImported == [
            .init(name: "agentCmdOverrides", reason: .invalidValue),
            .init(name: "agentDefaultArgs", reason: .invalidValue)
        ])
    }

    @Test("other values of the settings file are dropped")
    func otherFileValues() throws {
        let fixture = try OrcaFixture()
        try fixture.writeSettingsFile(#"{"terminal.fontSize": 16, "some.token": "MARKER"}"#)
        let file = try OrcaSettingsFile(contentsOf: fixture.home.appending(path: ".orca/settings.json"))
        #expect(file.value(of: .terminalFontSize) == .number(16))
        #expect(!String(reflecting: file).contains("MARKER"))
    }

    // MARK: - Projects

    // spectra-scenario: orca-settings-import / Local and remote projects / local, remote and hidden projects
    @Test("local, remote and hidden projects")
    func projects() throws {
        let settings = try OrcaFixture().write(projects: """
            [{"path": "/work/a", "displayName": "A", "kind": "git"},
             {"path": "/work/b", "executionHostId": "local", "kind": "folder"},
             {"path": "/srv/x", "connectionId": "c1"},
             {"path": "/srv/y", "executionHostId": "ssh:box"},
             {"path": "/work/c", "hiddenAt": 5}, 42, {"path": {"x": "/work/d"}}]
            """).read()
        #expect(settings.projects == [
            .init(path: "/work/a", name: "A"), .init(path: "/work/b", name: "b")
        ])
        #expect(settings.notImported == [
            .init(name: "repos", reason: .remoteProjects(2)),
            .init(name: "repos", reason: .hiddenProjects(1)),
            .init(name: "repos", reason: .invalidProjects(2))
        ])
    }

    // spectra-scenario: orca-settings-import / Orca without projects / no projects document
    @Test("no projects document")
    func noProjects() throws {
        let settings = try OrcaFixture().write(schema: """
            CREATE TABLE profile_state_documents (domain TEXT, payload TEXT);
            INSERT INTO profile_state_documents VALUES ('settings', '{"terminalFontSize": 15}');
            """).read()
        #expect(settings.fontSize == 15)
        #expect(settings.projects.isEmpty)
        #expect(settings.notImported.isEmpty)
    }

    @Test("a project without an absolute path is refused")
    func relativeProject() throws {
        let settings = try OrcaFixture().write(projects: #"[{"path": "work"}, {"displayName": "x"}]"#).read()
        #expect(settings.projects.isEmpty)
        #expect(settings.notImported == [.init(name: "repos", reason: .invalidProjects(2))])
    }
}
