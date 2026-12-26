# orca-settings-import Specification

## Purpose

Defines how Logos brings settings from Orca, an open-source agent manager, into its own settings: finding the profile in use, reading it without touching it or its secrets, previewing the changes, and applying them. It exists so that an Orca user keeps their terminal, projects and `claude` launch options.

### Sources

Orca keeps a profile index, one SQLite database per profile, and an optional settings file. The settings file is a flat JSON object whose keys are names such as `terminal.fontSize`; it allows comments and trailing commas. The default profile uses the settings file `.orca/settings.json` in the home folder, and every other profile uses `settings.json` beside its database.

## Requirements

### Requirement: The Orca profile in use is located

Logos SHALL read the profile index to find the active profile and SHALL use the profile `local-default` when the index is absent. When that profile has no database, Logos SHALL report that no Orca settings were found.

#### Scenario: Locating the sources of a profile

- **WHEN** an import starts
- **THEN** the database and the settings file of the active profile are used

##### Example: sources by active profile

| Active profile in the index | Database | Settings file |
| --------------------------- | -------- | ------------- |
| (no index) | `orca/profiles/local-default/profile-state.db` | `.orca/settings.json` in the home folder |
| `local-default` | `orca/profiles/local-default/profile-state.db` | `.orca/settings.json` in the home folder |
| `work` | `orca/profiles/work/profile-state.db` | `orca/profiles/work/settings.json` |

#### Scenario: Profile name that leaves the profiles folder

- **WHEN** the index names a profile that is not a plain folder name
- **THEN** the import stops and reads nothing

##### Example: parent folder in the profile name

- **GIVEN** an index whose active profile is `../../other`
- **WHEN** the import starts
- **THEN** it stops with the unreadable-index error


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Reading leaves Orca untouched

Logos SHALL open the Orca database read-only and SHALL NOT change, create or remove a database, write-ahead log or settings file of Orca. The shared-memory index that SQLite keeps beside a write-ahead log holds locks and no settings, and is exempt. Reading SHALL work while Orca is running, SHALL include changes that are still in the write-ahead log, and SHALL NOT accept a result when the database file changed during an unlocked read.

#### Scenario: Reading a database at rest

- **WHEN** the database has no write-ahead log beside it
- **THEN** the values are read and the folder is unchanged

##### Example: folder is byte-identical afterwards

- **GIVEN** a profile database in write-ahead-log mode with no log file beside it
- **WHEN** the settings are read
- **THEN** the folder holds the same files with the same contents and modification times

#### Scenario: Reading while a writer is connected

- **WHEN** another process holds the database open with changes in its write-ahead log
- **THEN** the values include those changes

##### Example: value that is only in the log

- **GIVEN** a writer that changed the font size from 12 to 17 and has not checkpointed
- **WHEN** the settings are read
- **THEN** the font size is 17

#### Scenario: Database that keeps changing

- **WHEN** the database file changes during each of three unlocked reads
- **THEN** the import stops and asks the user to try again

##### Example: three changed reads in a row

- **GIVEN** a database file whose modification time differs before and after every read
- **WHEN** the settings are read
- **THEN** exactly three reads are made and the changed-while-reading error is reported


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Secrets are not read

Logos SHALL ask the database only for the values it can import, by name, so that no other value leaves the query, and SHALL NOT show, log or save the value of any other Orca setting. Settings that are not imported SHALL be reported by name and reason only.

#### Scenario: Secrets beside ordinary settings

- **WHEN** the Orca settings hold cookies, tokens and environment variables next to terminal settings
- **THEN** no output of the import contains their values

##### Example: marker strings stay out

- **GIVEN** Orca settings with a session cookie, an agent environment variable and a command for another agent, each holding a marker string
- **WHEN** the settings are read and the result, the report of settings not imported and every error text are written out
- **THEN** the marker strings appear in none of them


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: An unknown database format stops the import

Logos SHALL import nothing when the database version is not one it knows or when an expected table or document is missing or malformed, and SHALL say so.

#### Scenario: Format differs from the known one

- **WHEN** the database does not have the known version and structure
- **THEN** the import stops with an error that names the difference

##### Example: refused databases

| Database | Error |
| -------- | ----- |
| version 4 | unsupported version 4 |
| version 3 without the documents table | unexpected structure |
| version 3 whose settings document is a list | unexpected structure |
| a text file | not a database |


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: The settings file wins over the database

For a setting present in both sources, Logos SHALL use the settings file. It SHALL accept both the published names and the older internal names, preferring the published name. A settings file that cannot be parsed SHALL stop the import. The settings file SHALL NOT supply the `claude` command, its arguments or projects.

#### Scenario: Setting present in both sources

- **WHEN** the settings file and the database disagree
- **THEN** the value of the settings file is used

##### Example: precedence and older names

- **GIVEN** a database with font size 12, line height 1 and cursor blink on, and a settings file with a comment, `"terminal.fontSize": 16`, `"terminalFontSize": 20`, `"terminalLineHeight": 1.4` and `"agentCmdOverrides": {"claude": "/tmp/other"}`
- **WHEN** the settings are read
- **THEN** the font size is 16, the line height is 1.4, the cursor blinks, and there is no `claude` command

#### Scenario: Settings file with a syntax error

- **WHEN** the settings file exists and is not valid
- **THEN** the import stops

##### Example: unterminated object

- **GIVEN** a settings file containing `{"terminal.fontSize": 16`
- **WHEN** the settings are read
- **THEN** the unreadable-settings-file error is reported


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Only valid values are imported

Logos SHALL check each value against the range Orca documents for it. A value of the wrong type or outside its range SHALL be reported as not imported and SHALL NOT stop the import.

#### Scenario: Values outside their range

- **WHEN** a setting holds a value its range does not allow
- **THEN** the setting is reported as not imported and the others are imported

##### Example: accepted and refused values

| Setting | Value | Imported |
| ------- | ----- | -------- |
| `terminalFontSize` | 4 | yes |
| `terminalFontSize` | 101 | no |
| `terminalFontSize` | `"14"` | no |
| `terminalFontSize` | true | no |
| `terminalLineHeight` | 0.5 | yes |
| `terminalCursorOpacity` | 1.1 | no |
| `terminalCursorStyle` | `beam` | no |
| `terminalScrollbackRows` | 1000000 | yes |
| `terminalPaddingX` | -1 | no |
| `theme` | `system` | yes |

#### Scenario: Settings the terminal cannot honor

- **WHEN** a valid Orca setting has no counterpart in Logos
- **THEN** it is reported as not imported with the reason

##### Example: bold weight and one-sided Option

- **GIVEN** Orca settings with a bold weight of 700 and the Option key set to `left`
- **WHEN** the settings are read
- **THEN** both are reported as not imported and no Option key value is imported


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Palettes are resolved to colors

Logos SHALL turn the selected Orca theme of each slot into colors, from the built-in themes or the user's custom themes, with the color overrides of that slot on top. A theme that cannot be resolved SHALL be reported as not imported.

#### Scenario: Resolving a theme

- **WHEN** a slot names a theme and has color overrides
- **THEN** the imported palette holds the theme colors with the overrides applied

##### Example: built-in, custom and unknown themes

| Dark theme | Override | Background | Reported |
| ---------- | -------- | ---------- | -------- |
| `Ghostty Default Style Dark` | (none) | `#282c34` | no |
| `Ghostty Default Style Dark` | background ` ABC ` | `#aabbcc` | no |
| `custom:manual:mine` with background `#010203` | (none) | `#010203` | no |
| `plugin:some-plugin/night` | (none) | (no palette) | yes |
| `No Such Theme` | (none) | (no palette) | yes |


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: The claude command is imported without a shell

Logos SHALL split the `claude` command and default arguments of Orca into a program and arguments without running a shell, expanding only a leading `~/`, and SHALL refuse a text whose meaning depends on a shell, that sets environment variables, or that ties every launch to one session. A refused text SHALL be reported as not imported.

#### Scenario: Splitting a command

- **WHEN** Orca holds a command for `claude`
- **THEN** the program and the arguments are imported, or the command is reported as not imported

##### Example: accepted and refused commands

| Command | Program | Arguments |
| ------- | ------- | --------- |
| `/opt/tools/claude --model opus` | `/opt/tools/claude` | `--model`, `opus` |
| `"/opt/my tools/claude" --name 'a b'` | `/opt/my tools/claude` | `--name`, `a b` |
| `claude --model $MODEL` | (refused) | |
| `FOO=1 claude` | (refused) | |
| `env FOO=1 claude` | (refused) | |
| `claude; rm x` | (refused) | |
| `claude "unclosed` | (refused) | |
| `claude --session-id 1` | (refused) | |
| `~/bin/claude` | `bin/claude` in the home folder | |
| `/opt/claude --add-dir '/a (b)'` | `/opt/claude` | `--add-dir`, `/a (b)` |

#### Scenario: Permission bypass in the arguments

- **WHEN** the default arguments of Orca turn permission prompts off
- **THEN** that is imported as a separate request and removed from the arguments

##### Example: bypass is separated

- **GIVEN** the default arguments `--dangerously-skip-permissions --model opus --permission-mode bypassPermissions`
- **WHEN** the settings are read
- **THEN** the arguments are `--model`, `opus` and the import requests permission bypass


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Local projects are imported

Logos SHALL import the projects of Orca that are folders on this Mac and are not hidden in Orca, in their order, and SHALL report how many projects were left out and why.

#### Scenario: Local and remote projects

- **WHEN** Orca holds projects on this Mac, projects on other machines and hidden projects
- **THEN** only the visible ones on this Mac are imported

##### Example: local, remote and hidden projects

- **GIVEN** projects `/work/a` named `A`, `/work/b` with host `local`, one with an SSH connection, one with host `ssh:box`, and `/work/c` that is hidden
- **WHEN** the settings are read
- **THEN** the projects are `/work/a` named `A` and `/work/b` named `b`, and 2 remote projects and 1 hidden project are reported as not imported


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Changes are previewed before anything is applied

Logos SHALL show the current and the new value of every setting the import would change, and SHALL change nothing until the user applies the preview. Values equal to the current ones SHALL NOT be listed. Every change SHALL be selected at first except permission bypass.

#### Scenario: Building the preview

- **WHEN** the Orca settings are read
- **THEN** the preview lists the differences and leaves the settings of Logos as they are

##### Example: preview of three differences

- **GIVEN** default Logos settings, and Orca settings with theme `light`, font size 13, line height 1.3 and a request for permission bypass
- **WHEN** the preview is built
- **THEN** it lists the theme, the line height and the permission bypass, with only the permission bypass not selected, and the Logos settings are unchanged

#### Scenario: Applying a selection

- **WHEN** the user applies the preview
- **THEN** the selected changes take effect and the others do not

##### Example: one change turned off

- **GIVEN** a preview with a theme change, a line height change and a permission bypass request
- **WHEN** the theme change is turned off and the preview is applied
- **THEN** the line height is changed, and the theme and the permission bypass are not


<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: The import is applied completely or not at all

Logos SHALL save all selected changes together. When saving fails, it SHALL restore the settings that were in effect before and report the failure.

#### Scenario: Saving fails partway

- **WHEN** one of the settings files cannot be written
- **THEN** no change remains and the user sees that the import failed

##### Example: project list cannot be written

- **GIVEN** a preview with a line height change and a new project, and a project file that cannot be replaced
- **WHEN** the preview is applied
- **THEN** the import reports a failure, the line height is the previous one in memory and on disk, and the project list is unchanged

<!-- @trace
source: idd-130-import-orca-settings
updated: 2026-12-27
code:
  - README.md
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/Logos/Views/Settings/TerminalSettingsTab.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaThemeCatalog.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->