import Foundation
import LogosOrcaImport
import LogoSwitch
import Observation

/// One import of Orca's settings (#130): a preview of what would change, and applying the
/// part of it the user keeps selected.
@Observable
@MainActor
final class OrcaImportModel: Identifiable {

    enum ChangeID: Hashable {
        case theme
        case font, fontSize, fontWeight, lineHeight
        case cursorShape, cursorBlinks, cursorOpacity
        case darkPalette, lightPalette, separateLightPalette
        case padding, scrollback, optionKey
        case claudeProgram, claudeArguments, permissionBypass
        case projects
    }

    struct Change: Identifiable {
        let id: ChangeID
        let title: String
        let current: String
        let new: String
        var note: String?
        var isSelected = true
        /// Makes this change to settings that are not saved yet.
        fileprivate let edit: (inout Proposal) -> Void

        /// Two different values can still read the same, such as a palette with the name of
        /// the standard one or two numbers that round alike.
        fileprivate var telling: Change {
            guard current == new else { return self }
            return Change(
                id: id, title: title, current: current, new: "\(new) (another value)",
                note: note, isSelected: isSelected, edit: edit)
        }
    }

    struct Skipped: Hashable {
        /// Orca's name for the setting.
        let name: String
        let reason: String
    }

    enum Phase: Equatable {
        case loading
        case preview
        /// With the number of changes that were made.
        case applied(Int)
        /// Nothing was changed.
        case failed(String)
        /// The import failed, and these files hold imported values that could not be undone.
        case leftBehind([String], backups: [String])
    }

    /// What an import has to ask this Mac, replaceable in tests.
    struct Machine {
        var isFontInstalled: @MainActor (String) -> Bool = TerminalFont.isInstalled
        /// The executable for a path or for a name on the search path.
        var locateProgram: @MainActor (String) -> String? = Self.locate
        var folderExists: @MainActor (String) -> Bool = { path in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
                && isDirectory.boolValue
        }

        var replaceFile: SettingsBatch.Replace = SettingsBatch.rename

        @MainActor
        private static func locate(_ program: String) -> String? {
            guard program.contains("/") else {
                return ClaudeBinaryResolver.searchPath(
                    for: program, in: LoginShellEnvironment.resolve()["PATH"])
            }
            // A folder also counts as executable.
            var isDirectory: ObjCBool = false
            let manager = FileManager.default
            guard program.hasPrefix("/"), manager.isExecutableFile(atPath: program),
                  manager.fileExists(atPath: program, isDirectory: &isDirectory), !isDirectory.boolValue
            else { return nil }
            return program
        }
    }

    /// The settings an import can change, as one value.
    fileprivate struct Proposal: Equatable {
        var theme: GeneralSettings.Theme
        var appearance: TerminalAppearance
        var launch: AdvancedSettings.Launch
        var projects: [Project]
    }

    static let saveFailure = "The settings could not be saved, so nothing was changed."

    static func linkFailure(_ file: String) -> String {
        "\(file) is a link to another place. An import does not write there, so nothing was changed."
    }

    private(set) var phase = Phase.loading
    private(set) var changes: [Change] = []
    private(set) var skipped: [Skipped] = []
    /// Names of Orca settings that have no counterpart in Logos.
    private(set) var otherSettings: [String] = []

    private let general: GeneralSettings
    private let terminal: TerminalConfig
    private let advanced: AdvancedSettings
    private let projects: ProjectList
    private let machine: Machine

    init(
        general: GeneralSettings, terminal: TerminalConfig, advanced: AdvancedSettings,
        projects: ProjectList, machine: Machine = Machine()
    ) {
        self.general = general
        self.terminal = terminal
        self.advanced = advanced
        self.projects = projects
        self.machine = machine
    }

    /// Reads Orca's settings away from the main thread and shows the preview.
    func load(_ read: @escaping @Sendable () throws -> OrcaSettings) async {
        phase = .loading
        do {
            show(try await Task.detached(priority: .userInitiated) { try read() }.value)
        } catch {
            changes = []
            skipped = []
            otherSettings = []
            phase = .failed(error.localizedDescription)
        }
    }

    func show(_ orca: OrcaSettings) {
        skipped = orca.notImported.map { Skipped(name: $0.name, reason: $0.reason.description) }
        otherSettings = orca.otherSettings
        var orca = orca
        if let program = orca.program, let reason = refusal(of: program) {
            skipped.append(Skipped(name: "agentCmdOverrides", reason: reason))
            orca.dropCommand()
        }
        changes = (themeChanges(orca) + fontChanges(orca) + cursorChanges(orca)
            + colorChanges(orca) + otherTerminalChanges(orca) + launchChanges(orca)
            + projectChanges(orca)).map(\.telling)
        phase = .preview
    }

    func select(_ id: ChangeID, _ isSelected: Bool) {
        guard let index = changes.firstIndex(where: { $0.id == id }) else { return }
        changes[index].isSelected = isSelected
    }

    /// Makes the selected changes, all of them or none. They are made to the settings as they
    /// are now, so an edit since the preview survives.
    func apply() {
        let selected = changes.filter(\.isSelected)
        let before = current
        var after = before
        for change in selected { change.edit(&after) }
        do {
            try save(after, replacing: before)
            skipped += changes.filter { !$0.isSelected }
                .map { Skipped(name: $0.title, reason: "Not selected.") }
            phase = .applied(selected.count)
        } catch SettingsBatch.Failure.leftBehind(let files, let backups) {
            phase = .leftBehind(files, backups: backups)
        } catch SettingsBatch.Failure.link(let file) {
            phase = .failed(Self.linkFailure(file))
        } catch {
            phase = .failed(Self.saveFailure)
        }
    }

    // MARK: - Saving

    private var current: Proposal {
        Proposal(
            theme: general.theme, appearance: terminal.appearance,
            launch: advanced.launch, projects: projects.projects)
    }

    /// The settings in effect change only after every file is in place.
    private func save(_ after: Proposal, replacing before: Proposal) throws {
        var batch = SettingsBatch(directory: terminal.directory)
        if after.appearance != before.appearance { try terminal.add(after.appearance, to: &batch) }
        if after.theme != before.theme { try general.add(theme: after.theme, to: &batch) }
        if after.launch != before.launch { try advanced.add(after.launch, to: &batch) }
        if after.projects != before.projects { try projects.add(after.projects, to: &batch) }
        try batch.write(replace: machine.replaceFile)

        if after.appearance != before.appearance { terminal.adopt(after.appearance) }
        if after.theme != before.theme { general.adopt(theme: after.theme) }
        if after.launch != before.launch { advanced.adopt(after.launch) }
        if after.projects != before.projects { projects.adopt(after.projects) }
    }

    // MARK: - Finding the changes

    /// A change to one terminal setting, or nothing when it already has the new value.
    private func terminalChange<Value: Equatable>(
        _ id: ChangeID, _ title: String,
        _ setting: WritableKeyPath<TerminalAppearance, Value>, to new: Value?,
        _ describe: (Value) -> String
    ) -> [Change] {
        let old = terminal.appearance[keyPath: setting]
        guard let new, new != old else { return [] }
        return [Change(id: id, title: title, current: describe(old), new: describe(new)) {
            $0.appearance[keyPath: setting] = new
        }]
    }

    private func themeChanges(_ orca: OrcaSettings) -> [Change] {
        guard let new = orca.theme.flatMap({ GeneralSettings.Theme(rawValue: $0.rawValue) }),
              new != general.theme
        else { return [] }
        return [Change(
            id: .theme, title: "App theme", current: general.theme.displayName, new: new.displayName
        ) { $0.theme = new }]
    }

    private func fontChanges(_ orca: OrcaSettings) -> [Change] {
        let installed = orca.fontFamilies.first(where: machine.isFontInstalled)
        if installed == nil, !orca.fontFamilies.isEmpty {
            skipped.append(Skipped(
                name: "terminalFontFamily",
                reason: "None of its fonts is installed on this Mac."))
        }
        return terminalChange(.font, "Font", \.fontName, to: installed) { $0 }
            + terminalChange(.fontSize, "Font size", \.fontSize, to: orca.fontSize.map { CGFloat($0) }) {
                Double($0).formatted()
            }
            + terminalChange(.fontWeight, "Font weight", \.fontWeight, to: orca.fontWeight) { $0.formatted() }
            + terminalChange(.lineHeight, "Line height", \.lineHeight, to: orca.lineHeight) { $0.formatted() }
    }

    private func cursorChanges(_ orca: OrcaSettings) -> [Change] {
        let shape = orca.cursorStyle.flatMap { TerminalCursorShape(rawValue: $0.rawValue) }
        return terminalChange(.cursorShape, "Cursor shape", \.cursorShape, to: shape, \.displayName)
            + terminalChange(.cursorBlinks, "Cursor blinks", \.cursorBlinks, to: orca.cursorBlinks, Self.onOff)
            + terminalChange(.cursorOpacity, "Cursor opacity", \.cursorOpacity, to: orca.cursorOpacity) {
                $0.formatted(.percent)
            }
    }

    private func colorChanges(_ orca: OrcaSettings) -> [Change] {
        paletteChange(
            .darkPalette, "Dark palette", \.darkPalette, to: orca.darkPalette,
            isCleared: orca.slotsWithoutPalette.contains(.dark))
            + paletteChange(
                .lightPalette, "Light palette", \.lightPalette, to: orca.lightPalette,
                isCleared: orca.slotsWithoutPalette.contains(.light))
            + terminalChange(
                .separateLightPalette, "Separate light palette", \.usesSeparateLightPalette,
                to: orca.usesSeparateLightPalette, Self.onOff)
    }

    private func paletteChange(
        _ id: ChangeID, _ title: String,
        _ setting: WritableKeyPath<TerminalAppearance, TerminalPalette?>, to orca: OrcaPalette?,
        isCleared: Bool
    ) -> [Change] {
        let new = orca.map { TerminalPalette($0) }
        guard new != nil || isCleared else { return [] }
        let old = terminal.appearance[keyPath: setting]
        return terminalChange(id, title, setting, to: .some(new)) { palette in
            guard let palette else { return "Logos colors" }
            guard let old, let new, palette == new, old.name == new.name else { return palette.name }
            let count = zip(old.colors, new.colors).count(where: { $0 != $1 })
            return "\(new.name), \(count == 1 ? "1 color differs" : "\(count) colors differ")"
        }
    }

    private func otherTerminalChanges(_ orca: OrcaSettings) -> [Change] {
        let optionKey: OptionKeyBehavior? = switch orca.optionKey {
        case .meta: .meta
        case .characters: .characters
        case .automatic: .automatic
        case nil: nil
        }
        return paddingChanges(orca)
            + terminalChange(.scrollback, "Scrollback lines", \.scrollbackLines, to: orca.scrollbackRows) {
                $0.formatted()
            }
            + terminalChange(.optionKey, "Option key", \.optionKey, to: optionKey, \.displayName)
    }

    private func paddingChanges(_ orca: OrcaSettings) -> [Change] {
        let old = (x: terminal.paddingX, y: terminal.paddingY)
        let new = (x: orca.paddingX ?? old.x, y: orca.paddingY ?? old.y)
        guard new != old else { return [] }
        return [Change(
            id: .padding, title: "Padding",
            current: "\(old.x.formatted()) × \(old.y.formatted())",
            new: "\(new.x.formatted()) × \(new.y.formatted())"
        ) {
            // The other direction may have been changed since the preview.
            if new.x != old.x { $0.appearance.paddingX = new.x }
            if new.y != old.y { $0.appearance.paddingY = new.y }
        }]
    }

    private func launchChanges(_ orca: OrcaSettings) -> [Change] {
        var changes = programChanges(orca)
        let arguments = advanced.extraArguments
        if let new = orca.arguments, new != arguments {
            changes.append(Change(
                id: .claudeArguments, title: "Arguments for claude",
                current: Self.commandLine(arguments), new: Self.commandLine(new),
                note: "Used by sessions you start from now on."
            ) { $0.launch.arguments = new })
        }
        if orca.requestsPermissionBypass, !advanced.dangerouslySkipPermissions {
            changes.append(Change(
                id: .permissionBypass, title: "Skip all permission prompts",
                current: "Off", new: "On",
                note: "claude would run commands and edit files without asking. Orca may have turned this on by itself.",
                isSelected: false
            ) { $0.launch.skipsPermissions = true })
        }
        return changes
    }

    /// Why this program for `claude` cannot be used here, or nil when it can.
    private func refusal(of program: String) -> String? {
        guard let path = machine.locateProgram(program) else {
            return "The program for claude is not on this Mac."
        }
        // The name can be a link to a shell.
        return OrcaSettings.startsAnotherProgram(RealPath.of(path))
            ? NotImported.Reason.startsAnotherProgram.description : nil
    }

    private func programChanges(_ orca: OrcaSettings) -> [Change] {
        guard let path = orca.program.flatMap(machine.locateProgram) else { return [] }
        let old = advanced.claudePathOverride ?? machine.locateProgram("claude")
        guard path != old else { return [] }
        return [Change(
            id: .claudeProgram, title: "Program for claude", current: old ?? "(none)", new: path,
            note: "Open sessions keep the program they started with."
        ) { $0.launch.claudePath = path }]
    }

    private func projectChanges(_ orca: OrcaSettings) -> [Change] {
        let present = orca.projects.filter { machine.folderExists($0.path) }
        if present.count < orca.projects.count {
            skipped.append(Skipped(
                name: "repos",
                reason: "\(orca.projects.count - present.count) whose folder no longer exists."))
        }
        let imported = present.map { Project(path: $0.path, name: $0.name) }
        let all = projects.adding(imported)
        let names = Dictionary(
            all.map { (RealPath.of($0.path), $0.name) }, uniquingKeysWith: { first, _ in first })
        let renamed = imported.count { names[RealPath.of($0.path)] != $0.name }
        if renamed > 0 {
            skipped.append(Skipped(
                name: "repos", reason: "\(renamed) whose folder is in the list under another name."))
        }
        let added = all.dropFirst(projects.projects.count)
        guard !added.isEmpty else { return [] }
        return [Change(
            id: .projects, title: "Projects",
            current: projects.projects.count.formatted(),
            new: "\(projects.projects.count + added.count): adds "
                + added.map { "\($0.name) (\(($0.path as NSString).abbreviatingWithTildeInPath))" }
                .joined(separator: ", ")
        ) { proposal in
            proposal.projects = ProjectList.adding(Array(added), to: proposal.projects)
        }]
    }

    /// The arguments with quotes around everything but plain words, so that it is clear where
    /// one ends.
    private static func commandLine(_ arguments: [String]) -> String {
        arguments.isEmpty ? "(none)" : arguments.map { argument in
            argument.wholeMatch(of: /[A-Za-z0-9_@%+=:,.\/~-]+/) != nil
                ? argument : "'" + argument.replacing("'", with: "'\\''") + "'"
        }.joined(separator: " ")
    }

    private static func onOff(_ value: Bool) -> String { value ? "On" : "Off" }
}

private extension TerminalPalette {
    init(_ orca: OrcaPalette) {
        self.init(
            name: orca.name, background: orca.background, foreground: orca.foreground,
            cursor: orca.cursor, cursorText: orca.cursorText,
            selectionBackground: orca.selectionBackground,
            selectionForeground: orca.selectionForeground, ansi: orca.ansi)
    }
}
