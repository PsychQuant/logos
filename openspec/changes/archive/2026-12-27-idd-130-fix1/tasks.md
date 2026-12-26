## 1. Settings of Logos

- [x] 1.1 Deliver "Saved arguments are passed to claude in order": nothing that turns prompts off is left, and showing the arguments does not change them; verification: `AdvancedSettingsTests` cover the examples "bypass spelled three ways", "removal brings two parts together" and "lines and arguments", and "arguments with and without the bypass switch" checks what the process is given
- [x] 1.2 Deliver "Terminal appearance is saved across launches", "Option key behavior is selectable" and "The app theme takes effect at once"; verification: `TerminalConfigTests` cover "colors without the number sign", `TerminalAppearanceTests` cover "Option key by layout" and apply settings to a recording terminal, and `GeneralSettingsTests` cover "from dark to light"
- [x] 1.3 Deliver "Project folders are kept in an ordered list" and "A project opens as the workspace"; verification: `ProjectListTests` cover "duplicate in the file", "file that cannot be written" and "the second of two projects"

## 2. Reading Orca

- [x] 2.1 Deliver "The Orca profile in use is located", "Reading leaves Orca untouched" and "An unknown database format stops the import"; verification: `OrcaLocationsTests` and `OrcaProfileDatabaseTests` cover their examples, including "a write in the middle of a read"
- [x] 2.2 [after: 2.1] Deliver "Secrets are not read", "The settings file wins over the database", "Only valid values are imported", "Palettes are resolved to colors" and "Local projects are imported"; verification: `OrcaSettingsTests` and `OrcaTerminalThemesTests` cover their examples, including "font size by settings file"
- [x] 2.3 [after: 2.1] Deliver "The claude command is imported without a shell"; verification: `OrcaCommandLineTests` cover the example table, and "the words are those of a shell" compares random texts with `/bin/sh`

## 3. Preview and apply

- [x] 3.1 [after: 1.1, 1.2, 1.3, 2.2, 2.3] Deliver "Changes are previewed before anything is applied" and "The import is applied completely or not at all"; verification: `OrcaImportModelTests` cover "arguments, palettes and projects", "report is kept" and "terminal file stays behind", and a visual check of the finished import in the running app
