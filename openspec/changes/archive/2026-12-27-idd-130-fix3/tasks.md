## 1. Reading Orca

- [x] 1.1 Deliver "Reading leaves Orca untouched", "Secrets are not read" and "An unknown database format stops the import"; verification: `OrcaProfileDatabaseTests` cover a linked database, `OrcaSettingsTests` cover "values of another type" and "no projects document"
- [x] 1.2 Deliver "Palettes are resolved to colors" and "The claude command is imported without a shell"; verification: `OrcaTerminalThemesTests` cover "overrides that nothing can carry", `OrcaCommandLineTests` cover "accepted and refused commands", "the words are those of a shell" and "set, unset and refused"

## 2. Settings of Logos

- [x] 2.1 Deliver "Terminal appearance is saved across launches", "Option key behavior is selectable", "Project folders are kept in an ordered list" and "Saved arguments are passed to claude in order"; verification: `TerminalConfigTests` cover "whole numbers only", `TerminalAppearanceTests` cover "Option key by layout", `ProjectListTests` cover "parent of a linked folder" and choose the item in the real menu, `AdvancedSettingsTests` cover "other settings are kept"

## 3. Preview and apply

- [x] 3.1 [after: 1.1, 1.2, 2.1] Deliver "Changes are previewed before anything is applied" and "The import is applied completely or not at all"; verification: `OrcaImportModelTests` cover "nothing selected", "arguments are cleared", "linked files are left alone", and "project list cannot be written" with files that were replaced and put back
