/// The settings of Orca that Logos reads, under the names of its database, with the values
/// Orca allows for them (`portable-settings.ts` in Orca).
enum OrcaSettingName: String, CaseIterable {
    case theme
    case terminalFontFamily
    case terminalFontSize
    case terminalFontWeight
    case terminalFontWeightBold
    case terminalLineHeight
    case terminalCursorStyle
    case terminalCursorBlink
    case terminalCursorOpacity
    case terminalThemeDark
    case terminalThemeLight
    case terminalUseSeparateLightTheme
    case terminalPaddingX
    case terminalPaddingY
    case terminalScrollbackRows
    case terminalMacOptionAsAlt
    case terminalColorOverrides
    case terminalColorOverridesLight
    case terminalColorOverridesSplit
    case terminalCustomThemes

    /// The JSON types of the values this setting can have, as SQLite names them.
    var types: [String] {
        switch self {
        case .theme, .terminalFontFamily, .terminalCursorStyle, .terminalThemeDark,
             .terminalThemeLight, .terminalMacOptionAsAlt:
            ["text"]
        case .terminalFontSize, .terminalFontWeight, .terminalFontWeightBold, .terminalLineHeight,
             .terminalCursorOpacity, .terminalPaddingX, .terminalPaddingY, .terminalScrollbackRows:
            ["integer", "real"]
        case .terminalCursorBlink, .terminalUseSeparateLightTheme, .terminalColorOverridesSplit:
            ["true", "false"]
        case .terminalColorOverrides, .terminalColorOverridesLight: ["object"]
        case .terminalCustomThemes: ["array"]
        }
    }

    /// Logos has nothing for this setting and only says so, for which its value is not
    /// needed. `true` stands for one that is set.
    var isOnlyReported: Bool { self == .terminalFontWeightBold }

    /// Read on their own, because only the entry for `claude` is wanted.
    static let commands = "agentCmdOverrides"
    static let arguments = "agentDefaultArgs"
    static let projects = "repos"
    static let settings = "settings"

    /// Whether a setting with this name is reported as one that can hold secrets. Only the
    /// name is known: the value has never left the database.
    static func canHoldSecrets(_ name: String) -> Bool {
        let name = name.lowercased()
        return ["cookie", "token", "secret", "password", "credential", "apikey", "defaultenv"]
            .contains(where: name.contains)
    }

    /// The name in the settings file, for the settings Orca keeps there.
    var publishedName: String? {
        switch self {
        case .theme: "appearance.theme"
        case .terminalFontFamily: "terminal.fontFamily"
        case .terminalFontSize: "terminal.fontSize"
        case .terminalFontWeight: "terminal.fontWeight"
        case .terminalFontWeightBold: "terminal.boldFontWeight"
        case .terminalLineHeight: "terminal.lineHeight"
        case .terminalCursorStyle: "terminal.cursorStyle"
        case .terminalCursorBlink: "terminal.cursorBlink"
        case .terminalCursorOpacity: "terminal.cursorOpacity"
        case .terminalThemeDark: "terminal.darkTheme"
        case .terminalThemeLight: "terminal.lightTheme"
        case .terminalUseSeparateLightTheme: "terminal.separateLightTheme"
        case .terminalPaddingX: "terminal.paddingX"
        case .terminalPaddingY: "terminal.paddingY"
        case .terminalScrollbackRows: "terminal.scrollbackRows"
        case .terminalMacOptionAsAlt, .terminalColorOverrides, .terminalColorOverridesLight,
             .terminalColorOverridesSplit, .terminalCustomThemes:
            nil
        }
    }

    func accepts(_ value: OrcaValue) -> Bool {
        switch self {
        case .theme: ["system", "dark", "light"].contains(value.string)
        case .terminalFontFamily, .terminalThemeDark, .terminalThemeLight:
            (value.string?.count ?? .max) <= 1_000
        case .terminalFontSize: isNumber(value, in: 4...100)
        case .terminalFontWeight: isNumber(value, in: 1...1_000)
        case .terminalFontWeightBold: value.number != nil
        case .terminalLineHeight: isNumber(value, in: 0.5...5)
        case .terminalCursorStyle: ["bar", "block", "underline"].contains(value.string)
        case .terminalCursorBlink, .terminalUseSeparateLightTheme, .terminalColorOverridesSplit:
            value.bool != nil
        case .terminalCursorOpacity: isNumber(value, in: 0...1)
        case .terminalPaddingX, .terminalPaddingY: isNumber(value, in: 0...512)
        case .terminalScrollbackRows:
            isNumber(value, in: 0...1_000_000) && value.number.map { $0.rounded() == $0 } == true
        case .terminalMacOptionAsAlt:
            ["auto", "true", "false", "left", "right"].contains(value.string)
        case .terminalColorOverrides, .terminalColorOverridesLight: value.object != nil
        case .terminalCustomThemes: value.list != nil
        }
    }

    private func isNumber(_ value: OrcaValue, in range: ClosedRange<Double>) -> Bool {
        value.number.map(range.contains) ?? false
    }
}
