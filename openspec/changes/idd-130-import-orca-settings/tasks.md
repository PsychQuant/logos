## 1. Terminal appearance

- [x] 1.1 Deliver "Terminal appearance is saved across launches" and "Default terminal appearance is unchanged": terminal settings are restored from `terminal.json`, bad values fall back one at a time, and an empty folder gives the present look; verification: `TerminalConfigTests` cover the examples "changed settings are read back", "one missing and one out-of-range value" and "default values"
- [x] 1.2 [after: 1.1] Deliver "A running terminal receives only the settings that changed", "The palette follows the appearance in effect" and "Option key behavior is selectable": a change reaches the running terminal without reapplying the rest; verification: `TerminalAppearanceTests` cover the examples "changing the font size leaves scrollback and cursor alone", "palette slot by appearance" and "Option key by layout"
- [ ] 1.3 [after: 1.2] Show controls for the new terminal settings in the Terminal tab of the Settings window, each bound to the saved setting; verification: `swift build` and a visual check of the tab in the running app

## 2. Launch arguments and projects

- [ ] 2.1 Deliver "Saved arguments are passed to claude in order": extra arguments are saved in `advanced.json` and passed one by one, and a bypass argument never enters the list; verification: `AdvancedSettingsTests` cover the examples "arguments with and without the bypass switch" and "bypass spelled three ways"
- [ ] 2.2 Deliver "Project folders are kept in an ordered list": projects are saved in `projects.json`, once per folder; verification: `ProjectListTests` cover the example "one known and one new folder"
- [ ] 2.3 [after: 2.2] Deliver "A project opens as the workspace": the File menu lists the saved projects and opens the chosen one in the front window; verification: visual check of the menu in the running app

## 3. Reading Orca

- [ ] 3.1 Deliver "The Orca profile in use is located" in the new `LogosOrcaImport` target, declared in `Package.swift` and `project.yml` and free of the Security framework; verification: `OrcaLocationsTests` cover the examples "sources by active profile" and "parent folder in the profile name", and `BuildGraphDriftTests` and `RedLineAuditTests` pass
- [ ] 3.2 [after: 3.1] Deliver "Reading leaves Orca untouched" and "An unknown database format stops the import"; verification: `OrcaProfileDatabaseTests` cover the examples "folder is byte-identical afterwards", "value that is only in the log", "three changed reads in a row" and "refused databases"
- [ ] 3.3 [after: 3.2] Deliver "The settings file wins over the database", "Only valid values are imported" and "Secrets are not read"; verification: `OrcaSettingsTests` cover the examples "precedence and older names", "unterminated object", "accepted and refused values", "bold weight and one-sided Option" and "marker strings stay out"
- [ ] 3.4 [after: 3.3] Deliver "Palettes are resolved to colors", with the source and MIT license of the built-in theme colors stated beside them and in `README.md`; verification: `OrcaTerminalThemesTests` cover the example "built-in, custom and unknown themes" and check that every built-in theme has 16 ANSI colors, a foreground and a background
- [ ] 3.5 [after: 3.3] Deliver "The claude command is imported without a shell" and "Local projects are imported"; verification: `OrcaCommandLineTests` cover the examples "accepted and refused commands" and "bypass is separated", and `OrcaSettingsTests` cover the example "two local projects and two remote ones"

## 4. Preview and apply

- [ ] 4.1 [after: 1.2, 2.1, 2.2, 3.4, 3.5] Deliver "Changes are previewed before anything is applied" and "The import is applied completely or not at all"; verification: `OrcaImportModelTests` cover the examples "preview of three differences", "one change turned off" and "project list cannot be written"
- [ ] 4.2 [after: 4.1] Open the preview from the General tab of the Settings window: it shows current and new values, a check box per change, the reason for each setting not imported, a note that a different `claude` program restarts open sessions, and the outcome after applying; verification: visual check in the running app with generated Orca settings, and a read-only preview of the real Orca profile on this Mac while Orca runs
- [ ] 4.3 [after: 4.2] Describe the import, its limits and the two new settings files in `README.md`; verification: content review against the shipped behavior, and `swift test` passes on a clean checkout of the commits
