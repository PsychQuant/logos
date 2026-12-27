import Testing
@testable import LogosOrcaImport

@Suite("Orca terminal themes")
struct OrcaTerminalThemesTests {

    private static let custom = """
        "terminalCustomThemes": [{"id": "manual:mine", "name": "Mine", "source": "manual",
          "terminal": {"background": "#010203", "foreground": "eee", "red": "#aa0000"}}]
        """

    // spectra-scenario: orca-settings-import / Resolving a theme / built-in, custom and unknown themes
    @Test("built-in, custom and unknown themes", arguments: [
        ("Ghostty Default Style Dark", "{}", "#282c34", nil),
        ("Ghostty Default Style Dark", #"{"background": " ABC "}"#, "#aabbcc", nil),
        ("custom:manual:mine", "{}", "#010203", nil),
        ("plugin:some-plugin/night", "{}", nil, .pluginTheme),
        ("No Such Theme", "{}", nil, .unknownTheme),
        ("", "{}", nil, nil)
    ] as [(String, String, String?, NotImported.Reason?)])
    func themes(theme: String, overrides: String, background: String?, reason: NotImported.Reason?) throws {
        let settings = try OrcaFixture().write(settings: """
            {"terminalThemeDark": "\(theme)", "terminalColorOverrides": \(overrides), \(Self.custom)}
            """).read()
        #expect(settings.darkPalette?.background == background)
        #expect(settings.slotsWithoutPalette == (theme.isEmpty ? [.dark] : []))
        #expect(settings.notImported == (reason.map { [.init(name: "terminalThemeDark", reason: $0)] } ?? []))
    }

    // spectra-scenario: orca-settings-import / Colors without a theme / overrides that nothing can carry
    @Test("overrides that nothing can carry", arguments: [
        (##""terminalThemeDark": "", "terminalColorOverrides": {"red": "#010203"}"##, "terminalColorOverrides"),
        (##""terminalColorOverridesLight": {"red": "#010203"}"##, "terminalColorOverridesLight"),
        (##""terminalThemeLight": "Builtin Tango Light", "terminalColorOverrides": {"red": "#010203"}"##, nil),
        (##""terminalThemeLight": "Builtin Tango Light", "terminalColorOverridesSplit": true, "terminalColorOverridesLight": {"red": "#010203"}, "terminalColorOverrides": {"red": "#010203"}"##, "terminalColorOverrides")
    ] as [(String, String?)])
    func colorsWithoutTheme(settings json: String, reported: String?) throws {
        let settings = try OrcaFixture().write(settings: "{\(json)}").read()
        #expect(settings.notImported == (reported.map { [.init(name: $0, reason: .colorsWithoutTheme)] } ?? []))
        // Where there is a theme, the light slot has the color.
        #expect(settings.lightPalette?.ansi[1] == (json.contains("Tango") ? "#010203" : nil))
    }

    // spectra-scenario: orca-settings-import / Resolving a theme / built-in, custom and unknown themes
    @Test("an override that is not a color is left out and reported")
    func invalidOverride() throws {
        let settings = try OrcaFixture().write(settings: """
            {"terminalThemeDark": "Ghostty Default Style Dark", "theme": "dark",
             "terminalColorOverrides": {"background": "sky", "red": 3, "cursor": null, "blue": "#00f"}}
            """).read()
        #expect(settings.darkPalette?.background == "#282c34")
        #expect(settings.darkPalette?.ansi[4] == "#0000ff")
        #expect(settings.notImported == [
            .init(name: "terminalColorOverrides", reason: .invalidColors(2))
        ])
    }

    @Test("only the custom themes in use leave the database")
    func unusedThemes() throws {
        let fixture = try OrcaFixture().write(settings: """
            {"terminalThemeDark": "custom:manual:mine", "terminalThemeLight": "custom:manual:other",
             "terminalCustomThemes": [
              {"id": "mine", "name": "Mine", "terminal": {"background": "#010203", "foreground": "#ffffff"}},
              {"id": "manual:other", "name": "MARKER", "terminal": {"background": "#040506", "foreground": "#ffffff"}},
              {"id": "third", "name": "MARKER"}]}
            """)
        try fixture.writeSettingsFile(#"{"terminal.lightTheme": "Builtin Tango Light"}"#)
        let file = try OrcaSettingsFile(contentsOf: fixture.home.appending(path: ".orca/settings.json"))
        let stored = try OrcaProfileDatabase(url: fixture.database).read { try OrcaStoredSettings($0, file: file) }
        #expect(!String(reflecting: stored).contains("MARKER"))
        #expect(try fixture.read().darkPalette?.background == "#010203")
    }

    @Test("a custom theme keeps its colors and gets the rest from the standard ones")
    func customColors() throws {
        let palette = try #require(try OrcaFixture().write(
            settings: "{\"terminalThemeLight\": \"custom:manual:mine\", \(Self.custom)}").read().lightPalette)
        #expect(palette.name == "Mine")
        #expect(palette.foreground == "#eeeeee")
        #expect(palette.ansi.count == 16)
        #expect(palette.ansi[1] == "#aa0000")
        #expect(palette.ansi[2] == "#4e9a06")
        #expect(palette.cursor == nil)
    }

    @Test("each slot uses its own overrides")
    func slotOverrides() throws {
        let settings = try OrcaFixture().write(settings: """
            {"terminalThemeDark": "Ghostty Default Style Dark", "terminalThemeLight": "Builtin Tango Light",
             "terminalColorOverridesSplit": true,
             "terminalColorOverrides": {"cursor": "#111111"}, "terminalColorOverridesLight": {"red": "#222222"}}
            """).read()
        #expect(settings.darkPalette?.cursor == "#111111")
        #expect(settings.lightPalette?.cursor == "#2e3434")
        #expect(settings.lightPalette?.ansi[1] == "#222222")
    }

    // spectra-scenario: orca-settings-import / Overrides from before the slots had their own / one set for both slots
    @Test("one set for both slots")
    func unsplitOverrides() throws {
        let settings = try OrcaFixture().write(settings: """
            {"theme": "system", "terminalThemeDark": "Ghostty Default Style Dark",
             "terminalThemeLight": "Builtin Tango Light", "terminalColorOverrides": {"cursor": "#111111"}}
            """).read()
        #expect(settings.darkPalette?.cursor == "#111111")
        #expect(settings.lightPalette?.cursor == "#111111")
    }

    @Test("every built-in theme is complete")
    func catalog() {
        #expect(OrcaTerminalThemes.builtIn.count == 31)
        for (name, palette) in OrcaTerminalThemes.builtIn {
            let colors = [palette.background, palette.foreground] + palette.ansi
                + [palette.cursor, palette.cursorText, palette.selectionBackground, palette.selectionForeground]
                .compactMap(\.self)
            #expect(palette.name == name)
            #expect(colors.count == 22, "\(name)")
            #expect(colors.allSatisfy { $0.wholeMatch(of: /#[0-9a-f]{6}/) != nil }, "\(name)")
        }
    }
}
