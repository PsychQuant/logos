import AppKit
import SwiftTerm

@MainActor
enum TerminalThemeApplier {

    /// Brings a terminal that shows `previous` (nil for a new one) to `appearance`, touching
    /// only what differs. Reapplying is not harmless: scrollback reflows the history, and
    /// the cursor would override a shape the program in the terminal has chosen.
    static func apply(
        _ appearance: ResolvedTerminalAppearance,
        replacing previous: ResolvedTerminalAppearance?,
        to view: TerminalView
    ) {
        let changes = appearance.changes(from: previous)
        if changes.contains(.font) {
            view.font = TerminalFont.resolve(
                name: appearance.font.name,
                size: appearance.font.size,
                weight: appearance.font.weight)
        }
        if changes.contains(.lineHeight) {
            view.lineSpacing = appearance.lineHeight
        }
        if changes.contains(.colors) {
            apply(appearance.colors, replacing: previous?.colors, to: view)
        }
        if changes.contains(.cursor) {
            view.getTerminal().setCursorStyle(style(for: appearance.cursor))
        }
        if changes.contains(.scrollback) {
            view.changeScrollback(
                appearance.scrollbackLines == 0 ? nil : appearance.scrollbackLines)
        }
        if changes.contains(.optionKey) {
            view.optionAsMetaKey = appearance.optionActsAsMeta
        }
    }

    private static func apply(
        _ colors: ResolvedTerminalAppearance.Colors,
        replacing previous: ResolvedTerminalAppearance.Colors?,
        to view: TerminalView
    ) {
        // Without a palette now or before, the terminal keeps its own ANSI and selection colors.
        if colors.palette != previous?.palette {
            let palette = colors.palette
            view.installColors((palette?.ansi ?? standardANSI).compactMap(SwiftTerm.Color.init(hex:)))
            view.selectedTextBackgroundColor = palette?.selectionBackground.flatMap(NSColor.init(hex:))
                ?? standardSelectionBackground
            view.selectedTextForegroundColor = palette?.selectionForeground.flatMap(NSColor.init(hex:))
                ?? .black
            view.caretTextColor = palette?.cursorText.flatMap(NSColor.init(hex:))
        }
        if colors.palette?.cursor != previous?.palette?.cursor
            || colors.cursorOpacity != previous?.cursorOpacity ?? 1 {
            let cursor = colors.palette?.cursor.flatMap(NSColor.init(hex:)) ?? .selectedControlColor
            view.caretColor = cursor.withAlphaComponent(colors.cursorOpacity)
        }
        if let background = NSColor(hex: colors.background) {
            view.nativeBackgroundColor = background
        }
        if let foreground = NSColor(hex: colors.foreground) {
            view.nativeForegroundColor = foreground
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
