## 1. Reading Orca

- [x] 1.1 Deliver "Secrets are not read", "The settings file wins over the database" and "Only valid values are imported"; verification: `OrcaTerminalThemesTests` check that only the custom themes in use leave the database, `OrcaSettingsTests` cover "names in the report", a font name with a comma and a bold weight that is not a number
- [x] 1.2 Deliver "Palettes are resolved to colors" and "The claude command is imported without a shell"; verification: `OrcaTerminalThemesTests` cover "overrides that nothing can carry" with the color of the light slot, `OrcaCommandLineTests` cover "set, unset and refused" with the reason and a command that is dropped

## 2. Settings of Logos

- [x] 2.1 Deliver "Terminal appearance is saved across launches" and "Project folders are kept in an ordered list"; verification: `TerminalConfigTests` cover "whole numbers only" through the binding of the field, `ProjectListTests` check that a saved list is replaced as a whole

## 3. Preview and apply

- [x] 3.1 [after: 1.1, 1.2, 2.1] Deliver "Changes are previewed before anything is applied" and "The import is applied completely or not at all"; verification: `OrcaImportModelTests` cover "one folder under another name", a preview without a difference, a padding that was edited later, a linked shell with arguments, and a new file in a folder that hands down an access list
