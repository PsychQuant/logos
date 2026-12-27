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
        ("claude", "claude", []),
        ("claude --name 'costs $5' 'a=b'", "claude", ["--name", "costs $5", "a=b"]),
        (#"claude --name """#, "claude", ["--name", ""]),
        (#"claude --name "a\qb""#, "claude", ["--name", #"a\qb"#]),
        ("claude --name 'a\nb'", "claude", ["--name", "a\nb"]),
        ("/opt/my-agent --fast", "/opt/my-agent", ["--fast"])
    ])
    func accepted(command: String, program: String, arguments: [String]) throws {
        let (settings, _) = try read(command: command)
        #expect(settings.program == program)
        #expect(settings.arguments ?? [] == arguments)
        #expect(settings.notImported.isEmpty)
    }

    // spectra-scenario: orca-settings-import / Splitting a command / accepted and refused commands
    @Test("a home folder shorthand is expanded")
    func tilde() throws {
        let (settings, home) = try read(command: "~/bin/claude")
        #expect(settings.program == "\(home)/bin/claude")
        #expect(settings.arguments == nil)
        #expect(settings.notImported.isEmpty)
    }

    // spectra-scenario: orca-settings-import / Splitting a command / the words are those of a shell
    @Test("the words are those of a shell")
    func sameAsAShell() throws {
        var random = SeededGenerator(seed: 130)
        let pieces = ["a", "b", "ab", "=", "~", "~/", "/", "-", " ", " ", "  ", "\t", "\u{a0}", "'", "'", "\"", "\"", "\\", "\\ ", "\n", "\r", "\u{2028}"]
        var texts: [String] = []
        for _ in 0..<400 {
            texts.append((0..<Int.random(in: 1...9, using: &random)).map { _ in
                pieces.randomElement(using: &random) ?? "" }.joined())
        }
        let fixture = try OrcaFixture().write()
        let writer = try OrcaFixture.Writer(fixture.database)
        var accepted: [(text: String, arguments: [String])] = []
        for text in texts {
            let json = try JSONSerialization.data(withJSONObject: ["agentDefaultArgs": ["claude": text]])
            try writer.set("settings", String(decoding: json, as: UTF8.self))
            let settings = try fixture.read()
            if settings.notImported.isEmpty { accepted.append((text, settings.arguments ?? [])) }
        }
        writer.close()
        #expect(accepted.count >= 100)

        // Only texts without anything to expand or run get here, so a shell can be given them.
        let script = accepted.map { "set -- \($0.text)\nprintf '%s\\0' \"$#\" \"$@\"" }.joined(separator: "\n")
        var words = try runShell(script, home: fixture.home.path)[...]
        for (text, arguments) in accepted {
            let count = Int(words.popFirst() ?? "") ?? 0
            let expected = Array(words.prefix(count))
            words = words.dropFirst(count)
            #expect(arguments == expected, "seed 130, text \(String(reflecting: text))")
        }
    }

    private func runShell(_ script: String, home: String) throws -> [String] {
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", script]
        shell.environment = ["HOME": home, "LC_ALL": "en_US.UTF-8"]
        let output = Pipe()
        shell.standardOutput = output
        try shell.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        shell.waitUntilExit()
        #expect(shell.terminationStatus == 0)
        return String(decoding: data, as: UTF8.self).split(separator: "\0", omittingEmptySubsequences: false)
            .dropLast().map(String.init)
    }

    // spectra-scenario: orca-settings-import / Splitting a command / accepted and refused commands
    @Test("refused commands", arguments: [
        ("claude --model $MODEL", NotImported.Reason.needsShell),
        ("FOO=1 claude", .setsEnvironment),
        ("env FOO=secret claude", .startsAnotherProgram),
        ("/usr/bin/env -S 'FOO=1 claude'", .startsAnotherProgram),
        ("setsid env FOO=secret claude", .startsAnotherProgram),
        ("/usr/bin/ENV FOO=secret claude", .startsAnotherProgram),
        ("setsid BASH -l claude", .startsAnotherProgram),
        ("/opt/my-agent A=1 claude", .startsAnotherProgram),
        ("'FOO=1' claude", .setsEnvironment),
        ("claude -- -report", .endsOptions),
        ("claude; rm x", .needsShell),
        (#"claude "unclosed"#, .needsShell),
        ("claude --session-id 1", .fixedSession),
        ("claude --resume", .fixedSession),
        ("claude `date`", .needsShell),
        ("claude *.md", .needsShell),
        ("claude # note", .needsShell),
        ("claude ~other/x", .needsShell),
        ("claude\nrm x", .needsShell),
        ("/bin/zsh -l claude", .startsAnotherProgram),
        ("claude --print", .fixedSession),
        ("claude -r1f2e", .fixedSession),
        ("claude -pc", .fixedSession),
        (#"claude --settings '{"env":{}}'"#, .inlineSettings),
        (#"claude --mcp-config='{"a":1}'"#, .inlineSettings),
        (#"claude --settings ' {"env":{}}'"#, .inlineSettings),
        (#"claude --mcp-config '[{"a":1}]'"#, .inlineSettings),
        ("claude --settings='\t\u{a0}{\"env\":{}}'", .inlineSettings),
        ("claude --settings '\u{feff}{\"env\":{}}'", .inlineSettings),
        ("claude \"costs $5\"", .needsShell),
        ("claude --name a\0b", .needsShell),
        ("claude =ls", .needsShell)
    ])
    func refused(command: String, reason: NotImported.Reason) throws {
        let (settings, _) = try read(command: command)
        #expect(settings.program == nil)
        #expect(settings.arguments == nil)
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

    @Test("removing a bypass flag does not make another one")
    func hiddenBypass() throws {
        let (settings, _) = try read(
            arguments: "--permission-mode --dangerously-skip-permissions bypassPermissions --verbose")
        #expect(settings.arguments == ["--verbose"])
        #expect(settings.requestsPermissionBypass)
    }

    // spectra-scenario: orca-settings-import / Arguments that are set to none / set, unset and refused
    @Test("set, unset and refused", arguments: [
        (nil, nil, nil), ("  ", nil, nil), ("claude", nil, nil), (nil, "", []), ("claude", "", []),
        (nil, "--model $X", nil), ("claude --verbose", "", ["--verbose"])
    ] as [(String?, String?, [String]?)])
    func empty(command: String?, arguments: String?, expected: [String]?) throws {
        let settings = try read(command: command, arguments: arguments).0
        #expect(settings.arguments == expected)
        #expect(settings.notImported == (arguments == "--model $X"
            ? [.init(name: "agentDefaultArgs", reason: .needsShell)] : []))
    }

    @Test("a command that is dropped takes its own arguments with it")
    func dropped() throws {
        var (settings, _) = try read(
            command: "claude --verbose --dangerously-skip-permissions", arguments: "--model opus")
        #expect(settings.arguments == ["--verbose", "--model", "opus"])
        #expect(settings.requestsPermissionBypass)
        settings.dropCommand()
        #expect(settings.program == nil)
        #expect(settings.arguments == ["--model", "opus"])
        #expect(!settings.requestsPermissionBypass)
    }
}
