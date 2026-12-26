import Foundation
import Testing
@testable import LogosOrcaImport

@Suite("Orca command line")
struct OrcaCommandLineTests {

    private func read(command: String? = nil, arguments: String? = nil) throws -> (OrcaSettings, home: String) {
        var settings: [String: Any] = [:]
        if let command { settings["agentCmdOverrides"] = ["claude": command] }
        if let arguments { settings["agentDefaultArgs"] = ["claude": arguments] }
        let json = String(decoding: try JSONSerialization.data(withJSONObject: settings), as: UTF8.self)
        let fixture = try OrcaFixture().write(settings: json)
        return (try fixture.read(), fixture.home.path)
    }

    // spectra-scenario: orca-settings-import / Splitting a command / accepted and refused commands
    @Test("accepted commands", arguments: [
        ("/opt/tools/claude --model opus", "/opt/tools/claude", ["--model", "opus"]),
        (#""/opt/my tools/claude" --name 'a b'"#, "/opt/my tools/claude", ["--name", "a b"]),
        ("/opt/claude --add-dir '/a (b)'", "/opt/claude", ["--add-dir", "/a (b)"]),
        (#"/opt/my\ tools/claude --x="1 2""#, "/opt/my tools/claude", ["--x=1 2"]),
        ("claude", "claude", [])
    ])
    func accepted(command: String, program: String, arguments: [String]) throws {
        let (settings, _) = try read(command: command)
        #expect(settings.program == program)
        #expect(settings.arguments == arguments)
        #expect(settings.notImported.isEmpty)
    }

    @Test("a home folder shorthand is expanded")
    func tilde() throws {
        let (settings, home) = try read(command: "~/bin/claude")
        #expect(settings.program == "\(home)/bin/claude")
    }

    // spectra-scenario: orca-settings-import / Splitting a command / accepted and refused commands
    @Test("refused commands", arguments: [
        ("claude --model $MODEL", NotImported.Reason.needsShell),
        ("FOO=1 claude", .setsEnvironment),
        ("env FOO=secret claude", .setsEnvironment),
        ("/usr/bin/env -i 'FOO=a b' claude", .setsEnvironment),
        ("nice env FOO=secret claude", .setsEnvironment),
        ("claude; rm x", .needsShell),
        (#"claude "unclosed"#, .needsShell),
        ("claude --session-id 1", .fixedSession),
        ("claude --resume", .fixedSession),
        ("claude `date`", .needsShell),
        ("claude *.md", .needsShell),
        ("claude # note", .needsShell),
        (#"claude "a\qb""#, .needsShell),
        ("claude ~other/x", .needsShell),
        ("claude\nrm x", .needsShell)
    ])
    func refused(command: String, reason: NotImported.Reason) throws {
        let (settings, _) = try read(command: command)
        #expect(settings.program == nil)
        #expect(settings.arguments.isEmpty)
        #expect(settings.notImported == [.init(name: "agentCmdOverrides", reason: reason)])
    }

    // spectra-scenario: orca-settings-import / Permission bypass in the arguments / bypass is separated
    @Test("bypass is separated")
    func bypass() throws {
        let (settings, _) = try read(
            arguments: "--dangerously-skip-permissions --model opus --permission-mode bypassPermissions")
        #expect(settings.arguments == ["--model", "opus"])
        #expect(settings.requestsPermissionBypass)
    }

    @Test("arguments of the command come before the default arguments")
    func order() throws {
        let (settings, _) = try read(command: "claude --verbose", arguments: "--model opus")
        #expect(settings.arguments == ["--verbose", "--model", "opus"])
        #expect(!settings.requestsPermissionBypass)
    }

    @Test("an empty command and empty arguments import nothing")
    func empty() throws {
        let (settings, _) = try read(command: "  ", arguments: "")
        #expect(settings == OrcaSettings())
    }
}
