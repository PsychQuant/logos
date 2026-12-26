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
        #expect(settings.arguments.isEmpty)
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

    @Test("an empty settings file sets nothing")
    func emptyFile() throws {
        let fixture = try OrcaFixture().write(settings: #"{"terminalFontSize": 12}"#)
        try fixture.writeSettingsFile("\n")
        #expect(try fixture.read().fontSize == 12)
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
             "terminalFontFamily": "\\"JetBrains Mono\\", 'Fira Code', Menlo, monospace",
             "terminalLineHeight": 1.25, "terminalCursorStyle": "underline",
             "terminalCursorBlink": false, "terminalCursorOpacity": 0.5,
             "terminalUseSeparateLightTheme": true, "terminalPaddingX": 3, "terminalPaddingY": 5,
             "terminalScrollbackRows": 9000, "terminalMacOptionAsAlt": "false"}
            """).read()
        #expect(settings.theme == .light)
        #expect(settings.fontSize == 15)
        #expect(settings.fontWeight == 500)
        #expect(settings.fontFamilies == ["JetBrains Mono", "Fira Code", "Menlo", "monospace"])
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
        #expect(settings.otherSettings == ["agentDefaultEnv", "opencodeSessionCookie"])

        let broken = try OrcaFixture().write(settings: json + "x")
        let error = #expect(throws: OrcaImportError.self) { try broken.read() }
        #expect(!String(reflecting: error).contains(marker))
        let message = try #require(error).localizedDescription
        #expect(!message.contains(marker))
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
             {"path": "/work/c", "hiddenAt": 5}]
            """).read()
        #expect(settings.projects == [
            .init(path: "/work/a", name: "A"), .init(path: "/work/b", name: "b")
        ])
        #expect(settings.notImported == [
            .init(name: "repos", reason: .remoteProjects(2)),
            .init(name: "repos", reason: .hiddenProjects(1))
        ])
    }

    @Test("a project without an absolute path is refused")
    func relativeProject() throws {
        let settings = try OrcaFixture().write(projects: #"[{"path": "work"}, {"displayName": "x"}]"#).read()
        #expect(settings.projects.isEmpty)
        #expect(settings.notImported == [.init(name: "repos", reason: .invalidProjects(2))])
    }
}
