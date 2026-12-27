import Foundation
import LogosOrcaImport
import Testing
@testable import Logos

@Suite("Orca import")
@MainActor
struct OrcaImportModelTests {

    /// The settings of a Logos that was just installed, in a folder of their own.
    @MainActor
    private struct Logos {
        let directory: String
        let general: GeneralSettings
        let terminal: TerminalConfig
        let advanced: AdvancedSettings
        let projects: ProjectList

        init(directory: String = NSTemporaryDirectory() + "logos-import-\(UUID().uuidString)") {
            self.directory = directory
            let persistence = SettingsPersistence(directory: directory)
            general = GeneralSettings(persistence: persistence)
            terminal = TerminalConfig(persistence: persistence)
            advanced = AdvancedSettings(persistence: persistence)
            projects = ProjectList(persistence: persistence)
        }

        func model(
            _ orca: OrcaSettings = OrcaSettings(),
            installedFonts: Set<String> = ["Menlo", "Monaco"],
            programs: [String: String] = ["claude": "/usr/local/bin/claude"],
            missingFolders: Set<String> = [],
            replaceFile: @escaping SettingsBatch.Replace = SettingsBatch.rename
        ) -> OrcaImportModel {
            let model = OrcaImportModel(
                general: general, terminal: terminal, advanced: advanced, projects: projects,
                machine: .init(
                    isFontInstalled: { installedFonts.contains($0) },
                    locateProgram: { programs[$0] },
                    folderExists: { !missingFolders.contains($0) },
                    replaceFile: replaceFile))
            model.show(orca)
            return model
        }

        /// The settings as the next launch would find them.
        func reloaded() -> Logos { Logos(directory: directory) }
    }

    private func orca(_ edit: (inout OrcaSettings) -> Void) -> OrcaSettings {
        var settings = OrcaSettings()
        edit(&settings)
        return settings
    }

    // spectra-scenario: orca-settings-import / Home folder of a UI test / home folder by launch arguments
    @Test("home folder by launch arguments", arguments: [
        (["Logos"], nil),
        (["Logos", "--orca-home", "/tmp/made-up"], nil),
        (["Logos", "--ui-testing", "--orca-home", "/tmp/made-up"], "/tmp/made-up")
    ] as [([String], String?)])
    func orcaHome(arguments: [String], folder: String?) {
        #expect(OrcaImportView.orcaHome(for: arguments).path
            == folder ?? FileManager.default.homeDirectoryForCurrentUser.path)
    }

    // MARK: - Preview

    // spectra-scenario: orca-settings-import / Building the preview / preview of three differences
    @Test("preview of three differences")
    func preview() {
        let logos = Logos()
        let model = logos.model(orca {
            $0.theme = .light
            $0.fontSize = 13
            $0.lineHeight = 1.3
            $0.requestsPermissionBypass = true
        })
        #expect(model.changes.map(\.id) == [.theme, .lineHeight, .permissionBypass])
        #expect(model.changes.map(\.isSelected) == [true, true, false])
        #expect(logos.general.theme == .dark)
        #expect(logos.terminal.appearance == .default)
        #expect(!logos.advanced.dangerouslySkipPermissions)
        #expect(!FileManager.default.fileExists(atPath: logos.directory))
    }

    @Test("a change shows the current and the new value")
    func currentAndNew() throws {
        let model = Logos().model(orca { $0.fontSize = 15; $0.paddingX = 2 })
        let size = try #require(model.changes.first { $0.id == .fontSize })
        #expect(size.current == "13")
        #expect(size.new == "15")
        let padding = try #require(model.changes.first { $0.id == .padding })
        #expect(padding.current == "8 × 8")
        #expect(padding.new == "2 × 8")
    }

    // spectra-scenario: orca-settings-import / Values that look alike / arguments, palettes and projects
    @Test("arguments, palettes and projects")
    func lookAlikes() throws {
        func shown(_ id: OrcaImportModel.ChangeID, _ logos: Logos, _ orca: OrcaSettings) throws -> [String] {
            let change = try #require(logos.model(orca).changes.first { $0.id == id })
            return [change.current, change.new]
        }
        let logos = Logos()
        logos.advanced.extraArguments = ["--name", "a", "b"]
        #expect(try shown(.claudeArguments, logos, orca { $0.arguments = ["--name", "a b"] })
            == ["--name a b", "--name 'a b'"])
        logos.advanced.extraArguments = ["--name"]
        #expect(try shown(.claudeArguments, logos, orca { $0.arguments = ["--name", ""] })
            == ["--name", "--name ''"])
        logos.advanced.extraArguments = []
        #expect(try shown(.claudeArguments, logos, orca { $0.arguments = ["None"] }) == ["(none)", "None"])
        #expect(try shown(.claudeArguments, logos, orca { $0.arguments = ["(none)"] })
            == ["(none)", "'(none)'"])
        #expect(try shown(.darkPalette, logos, orca {
            $0.darkPalette = OrcaPalette(
                name: "Logos colors", background: "#000001", foreground: "#000002",
                ansi: Array(repeating: "#000007", count: 16))
        }) == ["Logos colors", "Logos colors (another value)"])

        var ansi = Array(repeating: "#000007", count: 16)
        logos.terminal.darkPalette = TerminalPalette(
            name: "Mine", background: "#000001", foreground: "#000002", ansi: ansi)
        ansi[3] = "#111111"
        ansi[4] = "#222222"
        #expect(try shown(.darkPalette, logos, orca {
            $0.darkPalette = OrcaPalette(
                name: "Mine", background: "#000001", foreground: "#000002", ansi: ansi)
        }) == ["Mine", "Mine, 2 colors differ"])

        #expect(try shown(.projects, logos, orca { $0.projects = [.init(path: "/work/a", name: "A")] })
            == ["0", "1: adds A (/work/a)"])
    }

    @Test("nothing to change")
    func nothing() {
        #expect(Logos().model().changes.isEmpty)
    }

    // MARK: - What depends on this Mac

    @Test("the first installed font of the list is used")
    func fontList() {
        let logos = Logos()
        let model = logos.model(orca { $0.fontFamilies = ["JetBrains Mono", "Monaco", "Menlo"] })
        model.apply()
        #expect(logos.terminal.fontName == "Monaco")
        #expect(model.skipped.isEmpty)
    }

    @Test("a font list without an installed font is reported")
    func missingFonts() {
        let model = Logos().model(orca { $0.fontFamilies = ["JetBrains Mono", "monospace"] })
        #expect(model.changes.isEmpty)
        #expect(model.skipped.map(\.name) == ["terminalFontFamily"])
    }

    @Test("the claude Logos already starts is not a change")
    func sameProgram() {
        #expect(Logos().model(orca { $0.program = "claude" }).changes.isEmpty)
        #expect(Logos().model(orca { $0.program = "/usr/local/bin/claude" }).changes.isEmpty)
    }

    @Test("another program is imported by its path", arguments: ["claude-next", "/opt/claude-next"])
    func otherProgram(name: String) {
        let logos = Logos()
        let programs = [
            "claude": "/usr/local/bin/claude", "claude-next": "/opt/claude-next",
            "/opt/claude-next": "/opt/claude-next"
        ]
        let model = logos.model(orca { $0.program = name }, programs: programs)
        #expect(model.changes.map(\.id) == [.claudeProgram])
        #expect(model.changes.first?.note == "Open sessions keep the program they started with.")
        model.apply()
        #expect(logos.advanced.claudePathOverride == "/opt/claude-next")
    }

    @Test("a program that is not on this Mac is reported")
    func missingProgram() {
        let model = Logos().model(orca { $0.program = "claude-next" })
        #expect(model.changes.isEmpty)
        #expect(model.skipped.map(\.name) == ["agentCmdOverrides"])
    }

    @Test("projects whose folder is gone are reported")
    func missingFolders() {
        let logos = Logos()
        let model = logos.model(
            orca { $0.projects = [.init(path: "/work/a", name: "A"), .init(path: "/gone", name: "G")] },
            missingFolders: ["/gone"])
        #expect(model.skipped.map(\.name) == ["repos"])
        model.apply()
        #expect(logos.projects.projects == [Project(path: "/work/a", name: "A")])
    }

    @Test("reasons from reading Orca are passed on")
    func reasons() {
        let model = Logos().model(orca {
            $0.notImported = [.init(name: "terminalFontWeightBold", reason: .noSeparateBoldWeight)]
            $0.otherSettings = ["telemetry"]
        })
        #expect(model.skipped.map(\.name) == ["terminalFontWeightBold"])
        #expect(model.otherSettings == ["telemetry"])
    }

    // MARK: - Applying

    // spectra-scenario: orca-settings-import / Applying a selection / one change turned off
    @Test("one change turned off")
    func selection() throws {
        let logos = Logos()
        let model = logos.model(orca {
            $0.theme = .light
            $0.lineHeight = 1.3
            $0.requestsPermissionBypass = true
        })
        model.select(.theme, false)
        model.apply()

        for settings in [logos, logos.reloaded()] {
            #expect(settings.general.theme == .dark)
            #expect(settings.terminal.lineHeight == 1.3)
            #expect(!settings.advanced.dangerouslySkipPermissions)
        }
        #expect(model.phase == .applied(1))
    }

    // spectra-scenario: orca-settings-import / Report after applying / report is kept
    @Test("report is kept")
    func reportAfterApplying() {
        let model = Logos().model(orca {
            $0.lineHeight = 1.3
            $0.notImported = [.init(name: "terminalFontWeightBold", reason: .noSeparateBoldWeight)]
        })
        let report = model.skipped
        model.apply()
        #expect(model.phase == .applied(1))
        #expect(!report.isEmpty)
        #expect(model.skipped == report)
    }

    // spectra-scenario: orca-settings-import / Report after applying / a change that was not selected
    @Test("a change that was not selected")
    func deselectedInTheReport() {
        let model = Logos().model(orca { $0.lineHeight = 1.3; $0.theme = .light })
        model.select(.theme, false)
        #expect(model.skipped.isEmpty)
        model.apply()
        #expect(model.phase == .applied(1))
        #expect(model.skipped == [.init(name: "App theme", reason: "Not selected.")])
    }

    // spectra-scenario: orca-settings-import / Slot without a palette / palette is removed
    @Test("palette is removed")
    func emptySlot() throws {
        let logos = Logos()
        logos.terminal.darkPalette = TerminalPalette(
            name: "Mine", background: "#000001", foreground: "#000002",
            ansi: Array(repeating: "#000007", count: 16))
        let model = logos.model(orca { $0.slotsWithoutPalette = [.dark, .light] })
        #expect(model.changes.map(\.id) == [.darkPalette])
        #expect(model.changes.first?.new == "Logos colors")
        model.apply()
        #expect(logos.terminal.darkPalette == nil)
    }

    // spectra-scenario: orca-settings-import / Settings file that is a link / linked files are left alone
    @Test("linked files are left alone", arguments: [true, false])
    func linkedFile(targetExists: Bool) throws {
        let logos = Logos()
        try FileManager.default.createDirectory(
            atPath: "\(logos.directory)-elsewhere", withIntermediateDirectories: true)
        let target = "\(logos.directory)-elsewhere/shared.json"
        if targetExists { try "{}".write(toFile: target, atomically: true, encoding: .utf8) }
        let file = "\(logos.directory)/terminal.json"
        try FileManager.default.createDirectory(atPath: logos.directory, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: file, withDestinationPath: target)

        let model = logos.model(orca { $0.lineHeight = 1.3; $0.theme = .light })
        model.apply()
        #expect(model.phase == .failed(OrcaImportModel.linkFailure("terminal.json")))
        #expect(logos.terminal.lineHeight == 1)
        #expect(logos.general.theme == .dark)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: file) == target)
        #expect(try FileManager.default.contentsOfDirectory(atPath: logos.directory) == ["terminal.json"])
        #expect((try? String(contentsOfFile: target, encoding: .utf8)) == (targetExists ? "{}" : nil))
    }

    // spectra-scenario: orca-settings-import / Report after applying / nothing selected
    @Test("nothing selected")
    func nothingSelected() {
        let logos = Logos()
        let model = logos.model(orca { $0.requestsPermissionBypass = true })
        model.apply()
        #expect(model.phase == .applied(0))
        #expect(model.skipped == [.init(name: "Skip all permission prompts", reason: "Not selected.")])
        #expect(!FileManager.default.fileExists(atPath: logos.directory))
    }

    @Test("a preview without a difference can be finished too")
    func nothingToChange() {
        let logos = Logos()
        let model = logos.model(OrcaSettings(notImported: [.init(name: "repos", reason: .remoteProjects(1))]))
        #expect(model.changes.isEmpty)
        model.apply()
        #expect(model.phase == .applied(0))
        #expect(model.skipped.map(\.name) == ["repos"])
    }

    // spectra-scenario: orca-settings-import / Projects that are known already / one folder under another name
    @Test("one folder under another name")
    func knownProject() throws {
        let logos = Logos()
        try logos.projects.add([Project(path: "/work/a", name: "Alpha"), Project(path: "/work/b", name: "B")])
        let model = logos.model(orca {
            $0.projects = [.init(path: "/work/a", name: "Work A"), .init(path: "/work/b", name: "B")]
        })
        #expect(model.changes.isEmpty)
        #expect(model.skipped == [
            .init(name: "repos", reason: "1 whose folder is in the list under another name.")
        ])
    }

    // spectra-scenario: orca-settings-import / Arguments that are set to none / arguments are cleared
    @Test("arguments are cleared")
    func clearedArguments() throws {
        let logos = Logos()
        logos.advanced.extraArguments = ["--model", "opus"]
        let model = logos.model(orca { $0.arguments = [] })
        #expect(try #require(model.changes.first).new == "(none)")
        model.apply()
        #expect(logos.advanced.extraArguments.isEmpty)
        #expect(logos.model(orca { _ in }).changes.isEmpty)
    }

    @Test("a program that is a link to a shell is refused")
    func linkedShell() throws {
        let link = NSTemporaryDirectory() + "my-claude-\(UUID().uuidString)"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "/bin/zsh")
        defer { try? FileManager.default.removeItem(atPath: link) }
        let model = Logos().model(orca {
            $0.program = link
            $0.arguments = ["--verbose"]
            $0.requestsPermissionBypass = true
        }, programs: [link: link])
        #expect(model.changes.isEmpty)
        #expect(model.skipped.map(\.name) == ["agentCmdOverrides"])
    }

    /// The output of a tool.
    private func run(_ tool: String, _ arguments: String...) throws -> String {
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    @Test("a replaced file keeps its permissions and its access list")
    func accessRights() throws {
        let logos = Logos()
        logos.terminal.lineHeight = 1.1
        let file = "\(logos.directory)/terminal.json"
        #expect(try run("/bin/chmod", "600", file).isEmpty)
        #expect(try run("/bin/chmod", "+a", "everyone allow read", file).isEmpty)
        logos.model(orca { $0.lineHeight = 1.3 }).apply()
        let text = try run("/bin/ls", "-le", file)
        #expect(text.hasPrefix("-rw-------"))
        #expect(text.contains("everyone allow read"))
        #expect(logos.reloaded().terminal.lineHeight == 1.3)
    }

    @Test("a file the import creates is readable by the user only")
    func newFile() throws {
        let logos = Logos()
        try FileManager.default.createDirectory(
            atPath: logos.directory, withIntermediateDirectories: true)
        // The folder hands down an access list that lets everyone read.
        #expect(try run("/bin/chmod", "+a", "everyone allow read,file_inherit", logos.directory).isEmpty)
        logos.model(orca { $0.arguments = ["--verbose"] }).apply()
        let listing = try run("/bin/ls", "-le", "\(logos.directory)/advanced.json")
        #expect(listing.hasPrefix("-rw-------"))
        #expect(!listing.contains("everyone"))
        #expect(logos.reloaded().advanced.extraArguments == ["--verbose"])
    }

    @Test("every kind of change arrives and is saved")
    func everything() {
        let logos = Logos()
        let palette = OrcaPalette(
            name: "P", background: "#000001", foreground: "#000002", cursor: "#000003",
            cursorText: "#000004", selectionBackground: "#000005", selectionForeground: "#000006",
            ansi: Array(repeating: "#000007", count: 16))
        let model = logos.model(orca {
            $0.theme = .system
            $0.fontFamilies = ["Monaco"]
            $0.fontSize = 15
            $0.fontWeight = 600
            $0.lineHeight = 1.3
            $0.cursorStyle = .underline
            $0.cursorBlinks = false
            $0.cursorOpacity = 0.4
            $0.darkPalette = palette
            $0.lightPalette = palette
            $0.usesSeparateLightPalette = true
            $0.paddingX = 1
            $0.paddingY = 2
            $0.scrollbackRows = 7000
            $0.optionKey = .characters
            $0.arguments = ["--model", "opus"]
            $0.requestsPermissionBypass = true
            $0.projects = [.init(path: "/work/a", name: "A")]
        })
        model.select(.permissionBypass, true)
        model.apply()

        var expected = TerminalAppearance()
        expected.fontName = "Monaco"
        expected.fontSize = 15
        expected.fontWeight = 600
        expected.lineHeight = 1.3
        expected.cursorShape = .underline
        expected.cursorBlinks = false
        expected.cursorOpacity = 0.4
        let colors = TerminalPalette(
            name: "P", background: "#000001", foreground: "#000002", cursor: "#000003",
            cursorText: "#000004", selectionBackground: "#000005", selectionForeground: "#000006",
            ansi: Array(repeating: "#000007", count: 16))
        expected.darkPalette = colors
        expected.lightPalette = colors
        expected.usesSeparateLightPalette = true
        expected.paddingX = 1
        expected.paddingY = 2
        expected.scrollbackLines = 7000
        expected.optionKey = .characters

        for settings in [logos, logos.reloaded()] {
            #expect(settings.general.theme == .system)
            #expect(settings.terminal.appearance == expected)
            #expect(settings.advanced.claudeExtraArgs == ["--dangerously-skip-permissions", "--model", "opus"])
            #expect(settings.projects.projects == [Project(path: "/work/a", name: "A")])
        }
    }

    @Test("settings changed after the preview are kept")
    func laterEdits() {
        let logos = Logos()
        // The vertical padding of Orca is that of Logos, so the preview does not change it.
        let model = logos.model(orca {
            $0.lineHeight = 1.3
            $0.paddingX = 2
            $0.paddingY = logos.terminal.paddingY
        })
        logos.terminal.fontSize = 20
        logos.terminal.paddingY = 30
        model.apply()
        #expect(logos.terminal.fontSize == 20)
        #expect(logos.terminal.paddingX == 2)
        #expect(logos.terminal.paddingY == 30)
        #expect(logos.terminal.lineHeight == 1.3)
    }

    // spectra-scenario: orca-settings-import / Saving fails partway / project list cannot be written
    @Test("project list cannot be written")
    func rollback() throws {
        let logos = Logos()
        logos.terminal.lineHeight = 1.1
        logos.advanced.extraArguments = ["--verbose"]
        var replaced: [String] = []
        let model = logos.model(orca {
            $0.theme = .light
            $0.lineHeight = 1.3
            $0.arguments = ["--model", "opus"]
            $0.projects = [.init(path: "/work/a", name: "A")]
        }, replaceFile: { source, destination in
            struct Refused: Error {}
            if destination.lastPathComponent == "projects.json" { throw Refused() }
            replaced.append(destination.lastPathComponent)
            try SettingsBatch.rename(source, destination)
        })
        model.apply()

        #expect(model.phase == .failed(OrcaImportModel.saveFailure))
        // Three were replaced, and the two that were there before were put back.
        #expect(replaced == ["terminal.json", "general.json", "advanced.json", "terminal.json", "advanced.json"])
        for settings in [logos, logos.reloaded()] {
            #expect(settings.terminal.lineHeight == 1.1)
            #expect(settings.advanced.extraArguments == ["--verbose"])
            #expect(settings.general.theme == .dark)
            #expect(settings.projects.projects.isEmpty)
        }
        let files = try FileManager.default.contentsOfDirectory(atPath: logos.directory)
        #expect(files.sorted() == ["advanced.json", "terminal.json"])
    }

    // spectra-scenario: orca-settings-import / Putting back fails too / terminal file stays behind
    @Test("terminal file stays behind")
    func failedRollback() throws {
        let logos = Logos()
        logos.terminal.lineHeight = 1.1
        var terminalReplacements = 0
        let model = logos.model(orca {
            $0.lineHeight = 1.3
            $0.projects = [.init(path: "/work/a", name: "A")]
        }, replaceFile: { source, destination in
            struct Refused: Error {}
            if destination.lastPathComponent == "projects.json" { throw Refused() }
            terminalReplacements += 1
            guard terminalReplacements == 1 else { throw Refused() }
            try SettingsBatch.rename(source, destination)
        })
        model.apply()

        let files = try FileManager.default.contentsOfDirectory(atPath: logos.directory)
        let backup = try #require(files.first { $0.hasPrefix("terminal.json.before-import-") })
        #expect(model.phase == .leftBehind(["terminal.json"], backups: [backup]))
        #expect(files.count == 2)
        try FileManager.default.removeItem(atPath: "\(logos.directory)/terminal.json")
        try FileManager.default.moveItem(
            atPath: "\(logos.directory)/\(backup)", toPath: "\(logos.directory)/restored.json")
        let restored: TerminalAppearance? = try SettingsPersistence(directory: logos.directory)
            .load(from: "restored.json")
        #expect(restored?.lineHeight == 1.1)
        #expect(logos.terminal.lineHeight == 1.1)
        #expect(logos.projects.projects.isEmpty)
    }

    @Test("only a file can be the program for claude")
    func programIsAFile() {
        let machine = OrcaImportModel.Machine()
        #expect(machine.locateProgram("/bin/ls") == "/bin/ls")
        #expect(machine.locateProgram("/tmp") == nil)
        #expect(machine.locateProgram("/bin/no-such-program") == nil)
    }

    // MARK: - Loading

    @Test("an error of reading Orca is shown")
    func readError() async {
        let logos = Logos()
        let model = logos.model()
        await model.load { throw OrcaImportError.notFound }
        #expect(model.phase == .failed("No Orca settings were found on this Mac."))
        #expect(model.changes.isEmpty)
    }

    @Test("a successful read shows the preview")
    func loading() async {
        let model = Logos().model()
        await model.load {
            var settings = OrcaSettings()
            settings.fontSize = 15
            return settings
        }
        #expect(model.phase == .preview)
        #expect(model.changes.map(\.id) == [.fontSize])
    }
}
