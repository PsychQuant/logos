import Foundation
import SwiftUI
import Testing
@testable import Logos

@Suite("TerminalConfig", .serialized)
@MainActor
struct TerminalConfigTests {

    @Test("default font is Menlo 13pt")
    func defaultFont() {
        let c = TerminalConfig(persistence: SettingsPersistence(directory: tempDir()))
        #expect(c.fontName == "Menlo")
        #expect(c.fontSize == 13)
    }

    @Test("default background is dark")
    func defaultBackground() {
        let c = TerminalConfig(persistence: SettingsPersistence(directory: tempDir()))
        #expect(c.backgroundColorHex == "#1e1e1e")
    }

    @Test("claude path resolves via which (or fallback when not installed)")
    func claudePathResolves() {
        let c = TerminalConfig(persistence: SettingsPersistence(directory: tempDir()))
        // System-dependent: may be nil on systems without claude
        // We just verify the resolver runs without crashing
        _ = c.resolvedClaudePath
    }

    @Test("custom claude path overrides which")
    func customClaudePath() {
        let c = TerminalConfig(
            claudePathOverride: "/opt/homebrew/bin/claude",
            persistence: SettingsPersistence(directory: tempDir()))
        #expect(c.resolvedClaudePath == "/opt/homebrew/bin/claude")
    }

    // claude binary discovery (searchPath / resolve order) moved to LogoSwitch's
    // ClaudeBinaryResolver in #34 — see ClaudeBinaryResolverTests. TerminalConfig
    // now delegates resolvedClaudePath to it (covered by customClaudePath above).

    // MARK: - Saved appearance (#130)

    // spectra-scenario: terminal-appearance / Appearance survives a relaunch / changed settings are read back
    @Test("changed settings are read back")
    func changedSettingsAreReadBack() {
        let persistence = SettingsPersistence(directory: tempDir())
        let first = TerminalConfig(persistence: persistence)
        first.fontSize = 15
        first.lineHeight = 1.2
        first.cursorShape = .bar
        first.scrollbackLines = 5000

        let second = TerminalConfig(persistence: persistence)
        #expect(second.fontSize == 15)
        #expect(second.lineHeight == 1.2)
        #expect(second.cursorShape == .bar)
        #expect(second.scrollbackLines == 5000)
    }

    // spectra-scenario: terminal-appearance / Incomplete or damaged values fall back one at a time / one missing and one out-of-range value
    @Test("one missing and one out-of-range value")
    func badValuesFallBackOneAtATime() throws {
        let c = try load(#"{"fontName": "Monaco", "fontSize": 9999}"#)
        #expect(c.fontName == "Monaco")
        #expect(c.fontSize == 13)
        #expect(c.lineHeight == 1)
    }

    // spectra-scenario: terminal-appearance / Incomplete or damaged values fall back one at a time / colors without the number sign
    @Test("colors without the number sign")
    func colorSpellings() throws {
        let c = try load(##"{"backgroundColorHex": " abcdef ", "foregroundColorHex": "#12"}"##)
        #expect(c.backgroundColorHex == "#abcdef")
        #expect(c.foregroundColorHex == "#d4d4d4")
    }

    @Test("a value of the wrong type falls back without affecting the others")
    func wrongTypesFallBack() throws {
        let c = try load(
            #"{"fontName": 7, "cursorShape": "beam", "cursorBlinks": "no", "scrollbackLines": 9000, "darkPalette": {"name": "x"}}"#)
        #expect(c.fontName == "Menlo")
        #expect(c.cursorShape == .block)
        #expect(c.cursorBlinks)
        #expect(c.darkPalette == nil)
        #expect(c.scrollbackLines == 9000)
    }

    @Test("a palette is saved with all its colors")
    func paletteRoundTrip() {
        let persistence = SettingsPersistence(directory: tempDir())
        let palette = TerminalPalette(
            name: "Mine", background: "#010203", foreground: "#f0f0f0",
            cursor: "#ff0000", cursorText: nil,
            selectionBackground: "#333333", selectionForeground: nil,
            ansi: (0..<16).map { String(format: "#0000%02x", $0) })
        TerminalConfig(persistence: persistence).darkPalette = palette
        #expect(TerminalConfig(persistence: persistence).darkPalette == palette)
    }

    // spectra-scenario: terminal-appearance / First launch without saved terminal settings / default values
    @Test("default values")
    func defaultValues() {
        let c = TerminalConfig(persistence: SettingsPersistence(directory: tempDir()))
        #expect(c.fontName == "Menlo")
        #expect(c.fontSize == 13)
        #expect(c.fontWeight == 400)
        #expect(c.lineHeight == 1)
        #expect(c.cursorShape == .block)
        #expect(c.cursorBlinks)
        #expect(c.cursorOpacity == 1)
        #expect(c.paddingX == 8)
        #expect(c.paddingY == 8)
        #expect(c.scrollbackLines == 500)
        #expect(c.optionKey == .meta)
        #expect(c.darkPalette == nil)
        #expect(c.lightPalette == nil)
        #expect(!c.usesSeparateLightPalette)
        #expect(c.backgroundColorHex == "#1e1e1e")
        #expect(c.foregroundColorHex == "#d4d4d4")
    }

    // spectra-scenario: terminal-appearance / Incomplete or damaged values fall back one at a time / palette without number signs
    @Test("palette without number signs")
    func paletteColors() throws {
        let ansi = (0..<16).map { $0 == 3 ? " abcdef " : "#000007" }
        let list = ansi.map { "\"\($0)\"" }.joined(separator: ", ")
        let appearance = try load("""
            {"darkPalette": {"name": "Mine", "background": "010203", "foreground": "#ffffff", "ansi": [\(list)]}}
            """)
        #expect(appearance.darkPalette?.background == "#010203")
        #expect(appearance.darkPalette?.ansi[3] == "#abcdef")
    }

    // spectra-scenario: terminal-appearance / Typing a number of lines / whole numbers only
    @Test("whole numbers only")
    func scrollbackNumber() {
        let config = TerminalConfig(persistence: SettingsPersistence(
            directory: NSTemporaryDirectory() + "logos-lines-\(UUID().uuidString)"))
        // What the field in Settings reads and writes.
        let entry = TerminalConfig.scrollbackField.entry(
            Binding(get: { config.scrollbackNumber }, set: { config.scrollbackNumber = $0 }))
        for typed in [1.9, -0.5, 1_000_000.5] {
            entry.wrappedValue = typed
            #expect(config.scrollbackLines == 500)
        }
        entry.wrappedValue = 900
        #expect(config.scrollbackLines == 900)
        entry.wrappedValue = 2_000_000
        #expect(config.scrollbackLines == 1_000_000)
    }

    @Test("a changed setting is saved in a new file, so that a failure leaves the old one whole")
    func replacedFile() throws {
        let directory = NSTemporaryDirectory() + "logos-terminal-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let config = TerminalConfig(persistence: SettingsPersistence(directory: directory))
        let number = {
            try FileManager.default.attributesOfItem(atPath: directory + "/terminal.json")[.systemFileNumber] as? Int
        }
        config.fontSize = 15
        let before = try number()
        config.fontSize = 16
        #expect(try number() != before)
        #expect(TerminalConfig(persistence: SettingsPersistence(directory: directory)).fontSize == 16)
    }

    private func load(_ json: String) throws -> TerminalConfig {
        let dir = tempDir()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: URL(fileURLWithPath: "\(dir)/terminal.json"))
        return TerminalConfig(persistence: SettingsPersistence(directory: dir))
    }

    private func tempDir() -> String {
        NSTemporaryDirectory() + "logos-terminal-\(UUID().uuidString)"
    }
}
