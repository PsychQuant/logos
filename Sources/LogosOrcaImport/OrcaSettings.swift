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
        case needsShell
        case setsEnvironment
        case startsAnotherProgram
        case inlineSettings
        case notFromFile
        case holdsSecrets
        case fixedSession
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
            case .needsShell: "It needs a shell to be understood, and Logos starts claude without one."
            case .setsEnvironment: "It sets environment variables, which can hold secrets."
            case .startsAnotherProgram: "It starts claude through another program, which Logos does not do."
            case .notFromFile: "Orca does not take it from the settings file."
            case .inlineSettings: "It carries settings as JSON, which can hold secrets."
            case .holdsSecrets: "It can hold secrets, which stay in Orca."
            case .fixedSession: "It names one session, or starts claude without a terminal."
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
    public var arguments: [String] = []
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
        let stored = try OrcaProfileDatabase(url: locations.database).read(OrcaStoredSettings.init)
        let file = try OrcaSettingsFile(contentsOf: locations.settingsFile)
        return OrcaSettingsReader(stored: stored, file: file, home: home).settings()
    }

    /// Whether a file is one of Orca's, also under another name. Nothing may be saved there.
    public static func isPartOfOrca(
        _ file: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        let path = RealPath.of(file.path)
        let folders = ["Library/Application Support/orca", ".orca"].map { home.appending(path: $0).path }
        let locations = try? OrcaLocations.find(home: home)
        let files = [locations?.database.path, locations?.settingsFile.path].compactMap(\.self)
        return folders.contains { path.hasPrefix(RealPath.of($0) + "/") }
            || files.contains { path == RealPath.of($0) }
    }
}
