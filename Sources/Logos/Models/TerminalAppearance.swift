import Foundation

/// A complete set of terminal colors.
public struct TerminalPalette: Codable, Equatable, Sendable {
    public var name: String
    public var background: String
    public var foreground: String
    public var cursor: String?
    public var cursorText: String?
    public var selectionBackground: String?
    public var selectionForeground: String?
    /// The 16 ANSI colors: black, red, green, yellow, blue, magenta, cyan, white, then the
    /// bright versions in the same order.
    public var ansi: [String]

    public init(
        name: String,
        background: String,
        foreground: String,
        cursor: String? = nil,
        cursorText: String? = nil,
        selectionBackground: String? = nil,
        selectionForeground: String? = nil,
        ansi: [String]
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

    /// Every color, set or not, always in the same order.
    var colors: [String?] {
        [background, foreground, cursor, cursorText, selectionBackground, selectionForeground] + ansi
    }

    /// This palette with every color as `#rrggbb`, or nil when one is missing or not a color.
    var normalized: TerminalPalette? {
        let hex = TerminalAppearance.hexColor
        let colors = colors.compactMap(\.self)
        guard ansi.count == 16, let background = hex(background), let foreground = hex(foreground),
              colors.allSatisfy({ hex($0) != nil })
        else { return nil }
        return TerminalPalette(
            name: name, background: background, foreground: foreground,
            cursor: cursor.flatMap(hex), cursorText: cursorText.flatMap(hex),
            selectionBackground: selectionBackground.flatMap(hex),
            selectionForeground: selectionForeground.flatMap(hex), ansi: ansi.compactMap(hex))
    }
}

public enum TerminalCursorShape: String, Codable, CaseIterable, Identifiable, Sendable {
    case block, bar, underline
    public var id: String { rawValue }
    public var displayName: String { rawValue.capitalized }
}

public enum OptionKeyBehavior: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Option sends the Meta prefix, for shell and editor shortcuts.
    case meta
    /// Option types the special characters of the keyboard layout.
    case characters
    /// Meta on the layouts U.S. and ABC, characters on all others.
    case automatic
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .meta: "Meta"
        case .characters: "Special characters"
        case .automatic: "Automatic"
        }
    }
}

/// Everything about how the terminal looks and how its Option key behaves (#130).
/// The defaults are the values the terminal used before these settings could be changed.
public struct TerminalAppearance: Codable, Equatable, Sendable {

    public static let fontSizes: ClosedRange<CGFloat> = 4...100
    public static let fontWeights: ClosedRange<Double> = 1...1000
    public static let lineHeights: ClosedRange<Double> = 0.5...5
    public static let opacities: ClosedRange<Double> = 0...1
    public static let paddings: ClosedRange<Double> = 0...512
    public static let scrollbackLineCounts: ClosedRange<Int> = 0...1_000_000

    public static let `default` = TerminalAppearance()

    public var fontName = "Menlo"
    public var fontSize: CGFloat = 13
    /// On the CSS scale, where 400 is regular and 700 is bold.
    public var fontWeight: Double = 400
    /// A multiple of the font's own line height.
    public var lineHeight: Double = 1

    public var cursorShape = TerminalCursorShape.block
    public var cursorBlinks = true
    public var cursorOpacity: Double = 1

    /// Used when the palette slot in effect is empty.
    public var backgroundColorHex = "#1e1e1e"
    public var foregroundColorHex = "#d4d4d4"
    public var darkPalette: TerminalPalette?
    public var lightPalette: TerminalPalette?
    public var usesSeparateLightPalette = false

    public var paddingX: Double = 8
    public var paddingY: Double = 8
    public var scrollbackLines = 500
    public var optionKey = OptionKeyBehavior.meta

    public init() {}

    /// Reads each setting on its own, so that one missing or bad value cannot reset the rest.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        func read<T: Decodable>(
            _ key: CodingKeys, or fallback: T, if isValid: (T) -> Bool = { _ in true }
        ) -> T {
            guard let value = try? container.decode(T.self, forKey: key), isValid(value) else {
                return fallback
            }
            return value
        }

        let standard = Self.default
        fontName = read(.fontName, or: standard.fontName)
        fontSize = read(.fontSize, or: standard.fontSize, if: Self.fontSizes.contains)
        fontWeight = read(.fontWeight, or: standard.fontWeight, if: Self.fontWeights.contains)
        lineHeight = read(.lineHeight, or: standard.lineHeight, if: Self.lineHeights.contains)
        cursorShape = read(.cursorShape, or: standard.cursorShape)
        cursorBlinks = read(.cursorBlinks, or: standard.cursorBlinks)
        cursorOpacity = read(.cursorOpacity, or: standard.cursorOpacity, if: Self.opacities.contains)
        backgroundColorHex = Self.hexColor(read(.backgroundColorHex, or: ""))
            ?? standard.backgroundColorHex
        foregroundColorHex = Self.hexColor(read(.foregroundColorHex, or: ""))
            ?? standard.foregroundColorHex
        darkPalette = read(.darkPalette, or: TerminalPalette?.none)?.normalized
        lightPalette = read(.lightPalette, or: TerminalPalette?.none)?.normalized
        usesSeparateLightPalette = read(
            .usesSeparateLightPalette, or: standard.usesSeparateLightPalette)
        paddingX = read(.paddingX, or: standard.paddingX, if: Self.paddings.contains)
        paddingY = read(.paddingY, or: standard.paddingY, if: Self.paddings.contains)
        scrollbackLines = read(
            .scrollbackLines, or: standard.scrollbackLines, if: Self.scrollbackLineCounts.contains)
        optionKey = read(.optionKey, or: standard.optionKey)
    }

    static func isHexColor(_ text: String) -> Bool {
        text.wholeMatch(of: /#[0-9a-fA-F]{6}/) != nil
    }

    /// The color as `#rrggbb`. The settings show a color as soon as `NSColor(hex:)` can read
    /// what was typed, which is also possible without `#` and with spaces around it.
    static func hexColor(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let color = text.hasPrefix("#") ? text : "#" + text
        return isHexColor(color) ? color : nil
    }
}

/// Terminal settings with the window appearance and the keyboard layout worked in: exactly
/// what a terminal has to show. Comparing two of these says what to apply.
struct ResolvedTerminalAppearance: Equatable {

    struct Font: Equatable {
        var name: String
        var size: CGFloat
        var weight: Double
    }

    struct Cursor: Equatable {
        var shape: TerminalCursorShape
        var blinks: Bool
    }

    struct Colors: Equatable {
        var palette: TerminalPalette?
        var background: String
        var foreground: String
        var cursorOpacity: Double
    }

    struct Changes: OptionSet {
        let rawValue: Int
        static let font = Changes(rawValue: 1 << 0)
        static let lineHeight = Changes(rawValue: 1 << 1)
        static let cursor = Changes(rawValue: 1 << 2)
        static let colors = Changes(rawValue: 1 << 3)
        static let scrollback = Changes(rawValue: 1 << 4)
        static let optionKey = Changes(rawValue: 1 << 5)
    }

    var font: Font
    var lineHeight: Double
    var cursor: Cursor
    var colors: Colors
    var scrollbackLines: Int
    var optionActsAsMeta: Bool

    init(_ appearance: TerminalAppearance, isLight: Bool, keyboardLayoutID: String?) {
        font = Font(
            name: appearance.fontName, size: appearance.fontSize, weight: appearance.fontWeight)
        lineHeight = appearance.lineHeight
        cursor = Cursor(shape: appearance.cursorShape, blinks: appearance.cursorBlinks)
        let palette = isLight && appearance.usesSeparateLightPalette
            ? appearance.lightPalette : appearance.darkPalette
        colors = Colors(
            palette: palette,
            background: palette?.background ?? appearance.backgroundColorHex,
            foreground: palette?.foreground ?? appearance.foregroundColorHex,
            cursorOpacity: appearance.cursorOpacity)
        scrollbackLines = appearance.scrollbackLines
        optionActsAsMeta = switch appearance.optionKey {
        case .meta: true
        case .characters: false
        case .automatic: Self.metaLayouts.contains(keyboardLayoutID ?? "")
        }
    }

    /// The two standard US layouts, as in Orca. Others that look like them, such as U.S.
    /// International, use Option to compose characters.
    private static let metaLayouts: Set = ["com.apple.keylayout.US", "com.apple.keylayout.ABC"]

    /// What has to be applied to a terminal that shows `previous`, or to a new one. A new
    /// terminal already has the default line height, cursor, scrollback and Option key, but
    /// not the default font and colors, which are Logos's own.
    func changes(from previous: ResolvedTerminalAppearance?) -> Changes {
        let base = previous ?? ResolvedTerminalAppearance(
            .default, isLight: false, keyboardLayoutID: nil)
        var changes: Changes = previous == nil ? [.font, .colors] : []
        if font != base.font { changes.insert(.font) }
        if lineHeight != base.lineHeight { changes.insert(.lineHeight) }
        if cursor != base.cursor { changes.insert(.cursor) }
        if colors != base.colors { changes.insert(.colors) }
        if scrollbackLines != base.scrollbackLines { changes.insert(.scrollback) }
        if optionActsAsMeta != base.optionActsAsMeta { changes.insert(.optionKey) }
        return changes
    }
}
