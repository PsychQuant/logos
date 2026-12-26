import Foundation

/// Turns the theme names of Orca into colors.
enum OrcaTerminalThemes {

    static let builtIn: [String: OrcaPalette] = OrcaThemeCatalog.colors.reduce(into: [:]) {
        let colors = $1.value.split(separator: " ").map { "#\($0)" }
        $0[$1.key] = OrcaPalette(
            name: $1.key,
            background: colors[0],
            foreground: colors[1],
            cursor: colors[2],
            cursorText: colors[3],
            selectionBackground: colors[4],
            selectionForeground: colors[5],
            ansi: Array(colors[6...]))
    }

    static let ansiNames = [
        "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white",
        "brightBlack", "brightRed", "brightGreen", "brightYellow", "brightBlue",
        "brightMagenta", "brightCyan", "brightWhite"
    ]

    /// What Orca's terminal shows for an ANSI color a custom theme leaves out: the defaults
    /// of xterm.js.
    private static let standardANSI = [
        "#2e3436", "#cc0000", "#4e9a06", "#c4a000", "#3465a4", "#75507b", "#06989a", "#d3d7cf",
        "#555753", "#ef2929", "#8ae234", "#fce94f", "#729fcf", "#ad7fa8", "#34e2e2", "#eeeeec"
    ]

    /// The user's own themes, under the names a setting selects them by.
    static func custom(_ themes: [OrcaValue]) -> [String: OrcaPalette] {
        themes.reduce(into: [:]) { result, value in
            guard let theme = value.object,
                  let id = theme["id"]?.string,
                  let colors = theme["terminal"]?.object,
                  let background = color(colors["background"]),
                  let foreground = color(colors["foreground"])
            else { return }
            let palette = OrcaPalette(
                name: theme["name"]?.string ?? "Custom theme",
                background: background, foreground: foreground, ansi: standardANSI)
            let source = theme["source"]?.string ?? "manual"
            result["custom:" + (id.contains(":") ? id : "\(source):\(id)")] =
                palette.overridden(with: colors)
        }
    }

    /// Orca accepts three or six digits, with or without `#`, and spaces around them.
    static func color(_ value: OrcaValue?) -> String? {
        guard let text = value?.string?.trimmingCharacters(in: .whitespaces),
              let digits = text.wholeMatch(of: /#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})/)?.output.1
        else { return nil }
        let full = digits.count == 3 ? digits.map { "\($0)\($0)" }.joined() : String(digits)
        return "#" + full.lowercased()
    }
}

extension OrcaPalette {

    /// Orca's names for the colors of a palette.
    static let colorNames = [
        "background", "foreground", "cursor", "cursorAccent", "selectionBackground", "selectionForeground"
    ] + OrcaTerminalThemes.ansiNames

    /// This palette with the colors that `overrides` names. Entries that are not colors are
    /// ignored, like Orca does.
    func overridden(with overrides: [String: OrcaValue]) -> OrcaPalette {
        func color(_ name: String) -> String? { OrcaTerminalThemes.color(overrides[name]) }
        var result = self
        result.background = color("background") ?? background
        result.foreground = color("foreground") ?? foreground
        result.cursor = color("cursor") ?? cursor
        result.cursorText = color("cursorAccent") ?? cursorText
        result.selectionBackground = color("selectionBackground") ?? selectionBackground
        result.selectionForeground = color("selectionForeground") ?? selectionForeground
        result.ansi = zip(OrcaTerminalThemes.ansiNames, ansi).map { color($0) ?? $1 }
        return result
    }
}
