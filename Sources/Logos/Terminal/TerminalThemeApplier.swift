import AppKit
import SwiftTerm

/// The parts of a terminal's look that are set one by one.
@MainActor
protocol TerminalDisplay: AnyObject {
    func show(font: ResolvedTerminalAppearance.Font)
    func show(lineHeight: Double)
    func show(colors: ResolvedTerminalAppearance.Colors, replacing previous: ResolvedTerminalAppearance.Colors?)
    func show(cursor: ResolvedTerminalAppearance.Cursor)
    func show(scrollbackLines: Int)
    func show(optionActsAsMeta: Bool)
}

@MainActor
enum TerminalThemeApplier {

    /// Brings a terminal that shows `previous` (nil for a new one) to `appearance`, touching
    /// only what differs. Reapplying is not harmless: scrollback reflows the history, and
    /// the cursor would override a shape the program in the terminal has chosen.
    static func apply(
        _ appearance: ResolvedTerminalAppearance,
        replacing previous: ResolvedTerminalAppearance?,
        to display: some TerminalDisplay
    ) {
        let changes = appearance.changes(from: previous)
        if changes.contains(.font) { display.show(font: appearance.font) }
        if changes.contains(.lineHeight) { display.show(lineHeight: appearance.lineHeight) }
        if changes.contains(.colors) {
            display.show(colors: appearance.colors, replacing: previous?.colors)
        }
        if changes.contains(.cursor) { display.show(cursor: appearance.cursor) }
        if changes.contains(.scrollback) { display.show(scrollbackLines: appearance.scrollbackLines) }
        if changes.contains(.optionKey) { display.show(optionActsAsMeta: appearance.optionActsAsMeta) }
    }
}

extension TerminalView: TerminalDisplay {

    func show(font: ResolvedTerminalAppearance.Font) {
        self.font = TerminalFont.resolve(name: font.name, size: font.size, weight: font.weight)
    }

    func show(lineHeight: Double) {
        lineSpacing = lineHeight
    }

    func show(cursor: ResolvedTerminalAppearance.Cursor) {
        getTerminal().setCursorStyle(Self.style(for: cursor))
    }

    func show(scrollbackLines: Int) {
        changeScrollback(scrollbackLines == 0 ? nil : scrollbackLines)
    }

    func show(optionActsAsMeta: Bool) {
        optionAsMetaKey = optionActsAsMeta
    }

    func show(
        colors: ResolvedTerminalAppearance.Colors,
        replacing previous: ResolvedTerminalAppearance.Colors?
    ) {
        // Without a palette now or before, the terminal keeps its own ANSI and selection colors.
        if colors.palette != previous?.palette {
            let palette = colors.palette
            installColors((palette?.ansi ?? Self.standardANSI).compactMap(SwiftTerm.Color.init(hex:)))
            selectedTextBackgroundColor = palette?.selectionBackground.flatMap(NSColor.init(hex:))
                ?? Self.standardSelectionBackground
            selectedTextForegroundColor = palette?.selectionForeground.flatMap(NSColor.init(hex:))
                ?? .black
            caretTextColor = palette?.cursorText.flatMap(NSColor.init(hex:))
        }
        if colors.palette?.cursor != previous?.palette?.cursor
            || colors.cursorOpacity != previous?.cursorOpacity ?? 1 {
            let cursor = colors.palette?.cursor.flatMap(NSColor.init(hex:)) ?? .selectedControlColor
            caretColor = cursor.withAlphaComponent(colors.cursorOpacity)
        }
        if let background = NSColor(hex: colors.background) {
            nativeBackgroundColor = background
        }
        if let foreground = NSColor(hex: colors.foreground) {
            nativeForegroundColor = foreground
        }
    }

    private static func style(for cursor: ResolvedTerminalAppearance.Cursor) -> CursorStyle {
        switch (cursor.shape, cursor.blinks) {
        case (.block, true): .blinkBlock
        case (.block, false): .steadyBlock
        case (.bar, true): .blinkBar
        case (.bar, false): .steadyBar
        case (.underline, true): .blinkUnderline
        case (.underline, false): .steadyUnderline
        }
    }

    /// SwiftTerm's own colors, which it does not expose, for a terminal whose palette is
    /// removed again.
    private static let standardANSI = [
        "#000000", "#990001", "#00a603", "#999900", "#0300b2", "#b200b2", "#00a5b2", "#bfbfbf",
        "#8a898a", "#e50001", "#00d800", "#e5e500", "#0700fe", "#e500e5", "#00e5e5", "#e5e5e5"
    ]
    private static let standardSelectionBackground = NSColor(
        srgbRed: 0, green: 166 / 255, blue: 178 / 255, alpha: 1)
}

private extension SwiftTerm.Color {
    convenience init?(hex: String) {
        guard let rgb = NSColor(hex: hex) else { return nil }
        self.init(
            red: UInt16(rgb.redComponent * 65535),
            green: UInt16(rgb.greenComponent * 65535),
            blue: UInt16(rgb.blueComponent * 65535))
    }
}

/// Internal (not private): #109 added a second consumer — `TerminalPaneView`
/// paints its window-padding gutter with the terminal's background color so the
/// inset area is indistinguishable from the terminal's own background.
extension NSColor {
    convenience init?(hex: String) {
        var hex = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        let r = CGFloat((value >> 16) & 0xff) / 255
        let g = CGFloat((value >> 8) & 0xff) / 255
        let b = CGFloat(value & 0xff) / 255
        self.init(srgbRed: r, green: g, blue: b, alpha: 1)
    }
}
