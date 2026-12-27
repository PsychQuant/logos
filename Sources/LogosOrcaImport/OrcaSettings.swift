import Foundation
import LogoSwitch

/// A setting that stays behind, and why. The value is never part of this.
public struct NotImported: Hashable, Sendable {

    public enum Reason: Hashable, Sendable, CustomStringConvertible {
        case invalidValue
        case noSeparateBoldWeight
        case oneSidedOption
        case unknownTheme
        case pluginTheme
        case invalidColors(Int)
        case colorsWithoutTheme
        case needsShell
        case setsEnvironment
        case startsAnotherProgram
        case inlineSettings
        case notFromFile
        case holdsSecrets
        case fixedSession
        case endsOptions
        case remoteProjects(Int)
        case hiddenProjects(Int)
        case invalidProjects(Int)

        public var description: String {
            switch self {
            case .invalidValue: "The value is not one Orca allows."
            case .noSeparateBoldWeight: "The terminal chooses the bold face of the font itself."
            case .oneSidedOption: "The terminal cannot treat the left and right Option keys differently."
            case .unknownTheme: "Logos does not know this theme."
            case .pluginTheme: "The theme belongs to an Orca plugin."
            case .invalidColors(let count): "\(count) left out: not a color."
            case .colorsWithoutTheme: "No theme is imported for this slot that the colors could change."
            case .needsShell: "It needs a shell to be understood, and Logos starts claude without one."
            case .setsEnvironment: "It sets environment variables, which can hold secrets."
            case .startsAnotherProgram: "It starts claude through another program, which Logos does not do."
            case .notFromFile: "Orca does not take it from the settings file."
            case .inlineSettings: "It carries settings as JSON, which can hold secrets."
            case .holdsSecrets: "It can hold secrets, which stay in Orca."
            case .fixedSession: "It names one session, or starts claude without a terminal."
            case .endsOptions: "It has a -- that ends the options, and Logos adds options of its own."
            case .remoteProjects(let count): "\(count) on other machines."
            case .hiddenProjects(let count): "\(count) hidden in Orca."
            case .invalidProjects(let count): "\(count) without a usable folder."
            }
        }
    }

    /// Orca's own name for the setting.
    public var name: String
    public var reason: Reason

    public init(name: String, reason: Reason) {
        self.name = name
        self.reason = reason
    }
}

public struct OrcaPalette: Equatable, Sendable {
    public var name: String
    public var background: String
    public var foreground: String
    public var cursor: String?
    public var cursorText: String?
    public var selectionBackground: String?
    public var selectionForeground: String?
    /// The 16 ANSI colors, bright ones last.
    public var ansi: [String]

    public init(
        name: String, background: String, foreground: String, cursor: String? = nil,
        cursorText: String? = nil, selectionBackground: String? = nil,
        selectionForeground: String? = nil, ansi: [String]
    ) {
        self.name = name
        self.background = background
        self.foreground = foreground
        self.cursor = cursor
        self.cursorText = cursorText
        self.selectionBackground = selectionBackground
        self.selectionForeground = selectionForeground
        self.ansi = ansi
    }
}

public struct OrcaProject: Equatable, Sendable {
    public var path: String
    public var name: String

    public init(path: String, name: String) {
        self.path = path
        self.name = name
    }
}

/// The settings of the Orca profile in use that Logos can import, already checked. A
/// setting Orca does not have, or that is in `notImported`, is nil or empty.
public struct OrcaSettings: Equatable, Sendable {

    public enum Theme: String, Sendable { case system, light, dark }
    public enum CursorStyle: String, Sendable { case block, bar, underline }
    public enum PaletteSlot: Sendable { case dark, light }
    public enum OptionKey: Sendable { case meta, characters, automatic }

    public var theme: Theme?

    /// In order of preference. The names are Orca's; which are installed is not checked.
    public var fontFamilies: [String] = []
    public var fontSize: Double?
    public var fontWeight: Double?
    public var lineHeight: Double?
    public var cursorStyle: CursorStyle?
    public var cursorBlinks: Bool?
    public var cursorOpacity: Double?
    public var darkPalette: OrcaPalette?
    public var lightPalette: OrcaPalette?
    /// The slots for which Orca is set to use no theme.
    public var slotsWithoutPalette: Set<PaletteSlot> = []
    public var usesSeparateLightPalette: Bool?
    public var paddingX: Double?
    public var paddingY: Double?
    public var scrollbackRows: Int?
    public var optionKey: OptionKey?

    /// The program Orca starts for `claude`: a path, or a name to look up.
    public var program: String?
    /// Those of the command and the default ones. Nil when Orca has no arguments set; empty
    /// when they are set to none.
    public var arguments: [String]?
    /// The default ones alone, as Orca has them.
    var defaultArguments: [String]?
    /// Orca starts `claude` with permission prompts turned off.
    public var requestsPermissionBypass = false

    public var projects: [OrcaProject] = []

    public var notImported: [NotImported] = []
    /// The names of the settings Logos has nothing for.
    public var otherSettings: [String] = []

    public init(notImported: [NotImported] = []) {
        self.notImported = notImported
    }

    /// Reads the profile in use without changing anything of Orca's.
    public static func read(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) throws -> OrcaSettings {
        let locations = try OrcaLocations.find(home: home)
        let file = try OrcaSettingsFile(contentsOf: locations.settingsFile)
        let stored = try OrcaProfileDatabase(url: locations.database)
            .read { try OrcaStoredSettings($0, file: file) }
        return OrcaSettingsReader(stored: stored, file: file, home: home).settings()
    }

    /// Leaves out the command for `claude`, and with it the arguments that belong to it.
    public mutating func dropCommand() {
        program = nil
        setArguments(defaultArguments)
    }

    mutating func setArguments(_ words: [String]?) {
        let separated = PermissionBypass.separate(from: words ?? [])
        arguments = words == nil ? nil : separated.arguments
        requestsPermissionBypass = separated.requestsBypass
    }

    /// Whether a program is known to start the one named in its arguments, like a shell.
    public static func startsAnotherProgram(_ path: String) -> Bool {
        OrcaCommandLine.isStarter(path)
    }
}
