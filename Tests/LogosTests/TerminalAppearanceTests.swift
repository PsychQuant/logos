import AppKit
import Testing
@testable import Logos

/// The pure half of applying terminal settings (#130): what a running terminal is asked
/// to show, and which part of it changed. A recorder stands in for the `TerminalView`, which
/// needs a window server.
@Suite("Terminal appearance")
struct TerminalAppearanceTests {

    private static let us = "com.apple.keylayout.US"

    private func resolve(
        _ edit: (inout TerminalAppearance) -> Void = { _ in },
        isLight: Bool = false,
        keyboardLayout: String? = us
    ) -> ResolvedTerminalAppearance {
        var appearance = TerminalAppearance.default
        edit(&appearance)
        return ResolvedTerminalAppearance(
            appearance, isLight: isLight, keyboardLayoutID: keyboardLayout)
    }

    // spectra-scenario: terminal-appearance / One setting changes while a terminal runs / changing the font size leaves scrollback and cursor alone
    @Test("changing the font size leaves scrollback and cursor alone")
    @MainActor
    func fontSizeChangesOnlyTheFont() {
        let terminal = RecordingTerminal()
        TerminalThemeApplier.apply(resolve { $0.fontSize = 15 }, replacing: resolve(), to: terminal)
        #expect(terminal.shown == ["font 15.0"])
    }

    @Test("every group reaches the terminal")
    @MainActor
    func everyGroup() {
        let terminal = RecordingTerminal()
        TerminalThemeApplier.apply(resolve {
            $0.fontSize = 15
            $0.lineHeight = 1.3
            $0.backgroundColorHex = "#000000"
            $0.cursorShape = .bar
            $0.scrollbackLines = 900
            $0.optionKey = .characters
        }, replacing: resolve(), to: terminal)
        #expect(terminal.shown == [
            "font 15.0", "line height 1.3", "background #000000 after #1e1e1e", "cursor bar",
            "scrollback 900", "meta false"
        ])
    }

    @Test("nothing changes when the settings are the same")
    func noChange() {
        #expect(resolve().changes(from: resolve()).isEmpty)
    }

    @Test("other settings change only their own group")
    func groups() {
        #expect(resolve { $0.lineHeight = 1.3 }.changes(from: resolve()) == [.lineHeight])
        #expect(resolve { $0.cursorShape = .bar }.changes(from: resolve()) == [.cursor])
        #expect(resolve { $0.cursorBlinks = false }.changes(from: resolve()) == [.cursor])
        #expect(resolve { $0.scrollbackLines = 900 }.changes(from: resolve()) == [.scrollback])
        #expect(resolve { $0.optionKey = .characters }.changes(from: resolve()) == [.optionKey])
        #expect(resolve { $0.cursorOpacity = 0.5 }.changes(from: resolve()) == [.colors])
        #expect(resolve { $0.backgroundColorHex = "#000000" }.changes(from: resolve()) == [.colors])
        // Padding is drawn around the terminal, not by it.
        #expect(resolve { $0.paddingX = 20 }.changes(from: resolve()).isEmpty)
    }

    @Test("a new terminal gets its font and colors, and otherwise only what differs from its defaults")
    func firstApplication() {
        #expect(resolve().changes(from: nil) == [.font, .colors])
        #expect(resolve { $0.scrollbackLines = 900 }.changes(from: nil) == [.font, .colors, .scrollback])
    }

    // spectra-scenario: terminal-appearance / Choosing the palette slot / palette slot by appearance
    @Test("palette slot by appearance", arguments: [
        (isLight: false, separate: false, slot: "dark"),
        (isLight: false, separate: true, slot: "dark"),
        (isLight: true, separate: false, slot: "dark"),
        (isLight: true, separate: true, slot: "light")
    ])
    func paletteSlot(_ row: (isLight: Bool, separate: Bool, slot: String)) {
        let resolved = resolve({
            $0.darkPalette = .plain(name: "dark", background: "#111111")
            $0.lightPalette = .plain(name: "light", background: "#eeeeee")
            $0.usesSeparateLightPalette = row.separate
        }, isLight: row.isLight)
        #expect(resolved.colors.palette?.name == row.slot)
        #expect(resolved.colors.background == (row.slot == "dark" ? "#111111" : "#eeeeee"))
    }

    @Test("a slot without a palette uses the background and foreground settings")
    func emptySlot() {
        let resolved = resolve({
            $0.darkPalette = .plain(name: "dark", background: "#111111")
            $0.usesSeparateLightPalette = true
        }, isLight: true)
        #expect(resolved.colors.palette == nil)
        #expect(resolved.colors.background == "#1e1e1e")
        #expect(resolved.colors.foreground == "#d4d4d4")
    }

    // spectra-scenario: terminal-appearance / Automatic Option key / Option key by layout
    @Test("Option key by layout", arguments: [
        (OptionKeyBehavior.meta, "com.apple.keylayout.German", true),
        (.characters, "com.apple.keylayout.US", false),
        (.automatic, "com.apple.keylayout.US", true),
        (.automatic, "com.apple.keylayout.ABC", true),
        (.automatic, "com.apple.keylayout.USInternational-PC", false),
        (.automatic, "com.apple.keylayout.German", false),
        (.automatic, "com.apple.inputmethod.TCIM.Zhuyin", false)
    ])
    func optionKey(_ row: (OptionKeyBehavior, String, Bool)) {
        let resolved = resolve({ $0.optionKey = row.0 }, keyboardLayout: row.1)
        #expect(resolved.optionActsAsMeta == row.2)
    }

    @Test("an unknown keyboard layout does not turn Option into Meta")
    func unknownLayout() {
        #expect(!resolve({ $0.optionKey = .automatic }, keyboardLayout: nil).optionActsAsMeta)
    }

    @Test("the default font is the one the terminal used before")
    func defaultFont() {
        let font = TerminalFont.resolve(name: "Menlo", size: 13, weight: 400)
        #expect(font.fontName == "Menlo-Regular")
        #expect(font.pointSize == 13)
    }

    @Test("a heavier weight picks a heavier face of the same family")
    func heavierFont() {
        let font = TerminalFont.resolve(name: "Menlo", size: 13, weight: 700)
        #expect(font.familyName == "Menlo")
        #expect(font.fontName == "Menlo-Bold")
    }

    @Test("a font that is not installed falls back to the system monospaced font")
    func missingFont() {
        let font = TerminalFont.resolve(name: "No Such Font", size: 11, weight: 400)
        #expect(font.isFixedPitch)
        #expect(font.pointSize == 11)
    }
}

@MainActor
private final class RecordingTerminal: TerminalDisplay {
    private(set) var shown: [String] = []

    func show(font: ResolvedTerminalAppearance.Font) { shown.append("font \(font.size)") }
    func show(lineHeight: Double) { shown.append("line height \(lineHeight)") }
    func show(
        colors: ResolvedTerminalAppearance.Colors, replacing previous: ResolvedTerminalAppearance.Colors?
    ) {
        shown.append("background \(colors.background) after \(previous?.background ?? "nothing")")
    }
    func show(cursor: ResolvedTerminalAppearance.Cursor) { shown.append("cursor \(cursor.shape)") }
    func show(scrollbackLines: Int) { shown.append("scrollback \(scrollbackLines)") }
    func show(optionActsAsMeta: Bool) { shown.append("meta \(optionActsAsMeta)") }
}

private extension TerminalPalette {
    static func plain(name: String, background: String) -> TerminalPalette {
        TerminalPalette(
            name: name, background: background, foreground: "#ffffff",
            ansi: Array(repeating: "#808080", count: 16))
    }
}
