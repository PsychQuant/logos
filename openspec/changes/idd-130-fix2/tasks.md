## 1. Reading Orca

- [x] 1.1 Deliver "Secrets are not read", "Only valid values are imported" and "An unknown database format stops the import"; verification: `OrcaSettingsTests` cover "values of another type" and "accepted and refused values", `OrcaProfileDatabaseTests` cover "refused databases"
- [x] 1.2 Deliver "The settings file wins over the database", "Palettes are resolved to colors" and "The Orca profile in use is located"; verification: `OrcaSettingsTests` cover "names in the report", `OrcaTerminalThemesTests` cover "one set for both slots", `OrcaImportModelTests` cover "home folder by launch arguments"
- [x] 1.3 Deliver "The claude command is imported without a shell"; verification: `OrcaCommandLineTests` cover the example table and "the words are those of a shell"

## 2. Settings of Logos

- [x] 2.1 Deliver "Saved arguments are passed to claude in order"; verification: `AdvancedSettingsTests` cover "lines and arguments", and "arguments with and without the bypass switch" follows the arguments up to the call that starts the process
- [x] 2.2 Deliver "Terminal appearance is saved across launches" and "Project folders are kept in an ordered list"; verification: `TerminalConfigTests` cover "palette without number signs", `ProjectListTests` cover "one folder under three names", and "the second of two projects" runs the action of the menu item

## 3. Preview and apply

- [x] 3.1 [after: 1.1, 1.2, 2.2] Deliver "Changes are previewed before anything is applied" and "The import is applied completely or not at all"; verification: `OrcaImportModelTests` cover "arguments, palettes and projects", "a change that was not selected", "palette is removed" and "links to Orca and to one file"
