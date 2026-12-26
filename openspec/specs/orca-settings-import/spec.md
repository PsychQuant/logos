# orca-settings-import Specification

## Purpose

Defines how Logos brings settings from Orca, an open-source agent manager, into its own settings: finding the profile in use, reading it without touching it or its secrets, previewing the changes, and applying them. It exists so that an Orca user keeps their terminal, projects and `claude` launch options.

### Sources

Orca keeps a profile index, one SQLite database per profile, and an optional settings file. The settings file is a flat JSON object whose keys are names such as `terminal.fontSize`; it allows comments and trailing commas. The default profile uses the settings file `.orca/settings.json` in the home folder, and every other profile uses `settings.json` beside its database.

## Requirements

### Requirement: The Orca profile in use is located

Logos SHALL read the profile index to find the active profile and SHALL use the profile `local-default` when the index is absent. The name of the profile SHALL be the name of one folder: not empty, not `.` or `..`, and without `/`; any other name SHALL stop the import. Symbolic links that the user has put in place of a profile folder or a settings file SHALL be followed. A UI test can name the home folder in which Orca is looked for with `--orca-home`; without `--ui-testing` that argument SHALL be ignored. When that profile has no database, Logos SHALL report that no Orca settings were found.

#### Scenario: Locating the sources of a profile

- **WHEN** an import starts
- **THEN** the database and the settings file of the active profile are used

##### Example: sources by active profile

| Active profile in the index | Database | Settings file |
| --------------------------- | -------- | ------------- |
| (no index) | `orca/profiles/local-default/profile-state.db` | `.orca/settings.json` in the home folder |
| `local-default` | `orca/profiles/local-default/profile-state.db` | `.orca/settings.json` in the home folder |
| `work` | `orca/profiles/work/profile-state.db` | `orca/profiles/work/settings.json` |
| `Work Mac 工作` | `orca/profiles/Work Mac 工作/profile-state.db` | `orca/profiles/Work Mac 工作/settings.json` |

#### Scenario: Profile name that leaves the profiles folder

- **WHEN** the index names a profile that is not a plain folder name
- **THEN** the import stops and reads nothing

##### Example: parent folder in the profile name

- **GIVEN** an index whose active profile is `../../other`
- **WHEN** the import starts
- **THEN** it stops with the unreadable-index error

#### Scenario: Home folder of a UI test

- **WHEN** Logos is started with launch arguments for a UI test
- **THEN** only those two arguments together change where Orca is looked for

##### Example: home folder by launch arguments

| Launch arguments | Home folder |
| ---------------- | ----------- |
| (none) | that of the user |
| `--orca-home /tmp/made-up` | that of the user |
| `--ui-testing --orca-home /tmp/made-up` | `/tmp/made-up` |


<!-- @trace
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Reading leaves Orca untouched

Logos SHALL open the Orca database read-only and SHALL NOT change, create or remove a database, write-ahead log or settings file of Orca. The shared-memory index that SQLite keeps beside a write-ahead log holds locks and no settings, and is exempt. Reading SHALL NOT keep Orca from writing: beside a write-ahead log only the shared read lock of SQLite is taken, and without one no lock at all. Reading SHALL work while Orca is running, SHALL include changes that are still in the write-ahead log, and SHALL NOT accept a result when the database file changed during an unlocked read.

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

#### Scenario: Orca writes during a read

- **WHEN** Orca saves a setting while an import is reading
- **THEN** Orca's change is saved at once and the import keeps the state it started with

##### Example: a write in the middle of a read

- **GIVEN** a writer connected to the database with font size 12 in its write-ahead log
- **WHEN** the writer changes the font size to 17 between two queries of one read
- **THEN** the change of the writer succeeds and both queries return 12


<!-- @trace
source: idd-130-fix1
updated: 2026-12-27
code:
  - Sources/LogoSwitch/PermissionBypass.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/GeneralSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Services/SettingsPersistence.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaTerminalThemes.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaFixture.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/GeneralSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Secrets are not read

Logos SHALL ask the database only for the values it can import, by name, and only when they have the type of that setting, so that no other value leaves the query. Of an object or a list it SHALL take only the entries it uses, and of a project only its path, its name, and whether it is remote or hidden. The settings file is one text and is parsed as a whole; of its values Logos SHALL keep only those it can import and that are allowed. Logos SHALL NOT show, log or save the value of any other Orca setting. Settings that are not imported SHALL be reported by name and reason only. A setting whose name contains `cookie`, `token`, `secret`, `password`, `credential`, `apikey` or `defaultenv`, in any case, SHALL be reported as one that can hold secrets, and not as a missing feature. The arguments for `claude` are imported as the user wrote them and are shown in full in the preview, where they can be turned off. Logos SHALL NOT claim to recognize a secret that the user typed into them as plain text.

#### Scenario: Secrets beside ordinary settings

- **WHEN** the Orca settings hold cookies, tokens and environment variables next to terminal settings
- **THEN** no output of the import contains their values

##### Example: marker strings stay out

- **GIVEN** Orca settings with a session cookie, an agent environment variable and a command for another agent, each holding a marker string
- **WHEN** the settings are read and the result, the report of settings not imported and every error text are written out
- **THEN** the marker strings appear in none of them, and the session cookie and the agent environment variables are reported as able to hold secrets

##### Example: values of another type

- **GIVEN** a marker string inside an object stored as the font size, as text stored as the line height, inside an override that is not a color, in a custom theme, in a list stored as the commands, in the connection of a project, and in the settings file as an object stored as the font size
- **WHEN** the settings are read
- **THEN** neither what was read from the database nor what was kept of the file contains the marker, and each of these except the custom theme is reported as not imported


<!-- @trace
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: An unknown database format stops the import

Logos SHALL import nothing when the database version is not one it knows or when an expected table or document is missing, malformed or present more than once, and SHALL say so.

#### Scenario: Format differs from the known one

- **WHEN** the database does not have the known version and structure
- **THEN** the import stops with an error that names the difference

##### Example: refused databases

| Database | Error |
| -------- | ----- |
| version 4 | unsupported version 4 |
| version 3 without the documents table | unexpected structure |
| version 3 whose settings document is a list | unexpected structure |
| version 3 with two settings documents | unexpected structure |
| version 3 with a projects document that has no value | unexpected structure |
| a text file | not a database |


<!-- @trace
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: The settings file wins over the database

For a setting present in both sources, Logos SHALL use the settings file. It SHALL accept both the published names and the older internal names. The published name wins, and the older one counts only when the published one is absent or its value is not allowed, as in Orca. A settings file with nothing but white space holds no settings, as in Orca; any other settings file that cannot be parsed SHALL stop the import. Beside comments and trailing commas, the other notations of JSON5 are read too. Settings without a published name (the Option key, the color overrides and the custom themes) SHALL come from the database only. The settings file SHALL NOT supply the `claude` command, its arguments or projects. Names in the file that are not imported SHALL be reported like those in the database.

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

#### Scenario: Unusual settings files

- **WHEN** the settings file is blank, or only the older name of a setting holds an allowed value
- **THEN** the values come from where Orca takes them

##### Example: font size by settings file

The database holds font size 12 in every row.

| Settings file | Font size |
| ------------- | --------- |
| a line break and nothing else | 12 |
| `{}` | 12 |
| `{"terminal.fontSize": 900, "terminalFontSize": 20}` | 20 |
| `{"terminal.fontSize": null}` | 12 |

#### Scenario: Setting only in the settings file

- **WHEN** the settings file holds names Logos does not import
- **THEN** the report lists the names without their values

##### Example: names in the report

- **GIVEN** a database with `minimap`, and a settings file with `editor.minimap`, `some.token` and `agentCmdOverrides`
- **WHEN** the settings are read
- **THEN** `editor.minimap` and `minimap` are listed as settings Logos has nothing for, `some.token` as able to hold secrets, and `agentCmdOverrides` as not taken from the file


<!-- @trace
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Only valid values are imported

Logos SHALL check each value against the range Orca documents for it. A value of the wrong type or outside its range SHALL be reported as not imported and SHALL NOT stop the import. A value of `null` SHALL count as a setting that is not set.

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
| `terminalScrollbackRows` | 1.9 | no |
| `terminalColorOverridesSplit` | 3 | no |
| `agentCmdOverrides` | 3 | no |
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
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Palettes are resolved to colors

Logos SHALL turn the selected Orca theme of each slot into colors, from the built-in themes or the user's custom themes, with the color overrides of that slot on top. A theme that cannot be resolved SHALL be reported as not imported, and so SHALL the number of overrides that are not colors, which are left out. A slot whose theme name is empty has no palette, which is different from a slot that is not set. Older Orca versions had one set of overrides for both slots: as in Orca, the dark overrides SHALL also apply to the light slot when it has none of its own, the overrides are not marked as split, the app theme is not `dark` and a separate light theme is not turned off.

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
| `Ghostty Default Style Dark` | background `sky` | `#282c34` | yes |
| (empty) | (none) | (no palette) | no |

#### Scenario: Overrides from before the slots had their own

- **WHEN** a profile has only the older set of overrides
- **THEN** both slots use it

##### Example: one set for both slots

- **GIVEN** the app theme `system`, a theme for each slot, the dark override cursor `#111111`, no light overrides and no mark that they are split
- **WHEN** the settings are read
- **THEN** the cursor is `#111111` in both palettes


<!-- @trace
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: The claude command is imported without a shell

Logos SHALL split the `claude` command and default arguments of Orca into a program and arguments without running a shell, with the words a shell would make of them. It SHALL expand only `~` alone or before `/` at the start of a word. It SHALL refuse a text whose meaning depends on a shell, a command that begins with an environment variable, a command whose program starts another one, options that name one session or run `claude` without a terminal (`--session-id`, `--resume`, `-r`, `--continue`, `-c`, `--print`, `-p`), and settings written inline as JSON, that is, an argument or its value after `=` that starts with `{` or `[`, because they can hold secrets. The programs that start another one are the shells `sh`, `bash`, `zsh`, `dash`, `ksh`, `csh`, `tcsh` and `fish`, and `env`, `nice`, `nohup`, `time`, `timeout`, `caffeinate`, `arch`, `sudo`, `doas`, `xargs`, `exec`, `command`, `eval`, `noglob` and `nocorrect`; the arguments of any other program are its own. A refused text SHALL be reported as not imported.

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
| `claude --name 'costs $5' 'a=b'` | `claude` | `--name`, `costs $5`, `a=b` |
| `claude --name ""` | `claude` | `--name`, (an empty argument) |
| `claude --name "a\qb"` | `claude` | `--name`, `a\qb` |
| `/opt/my-agent A=1 claude` | `/opt/my-agent` | `A=1`, `claude` |
| `/usr/bin/env -S 'FOO=1 claude'` | (refused) | |
| `/bin/zsh -l claude` | (refused) | |
| `claude --print` | (refused) | |
| `claude --settings '{"env":{}}'` | (refused) | |
| `claude --settings=' {"env":{}}'` | (refused) | |
| `claude --mcp-config '[{"a":1}]'` | (refused) | |

##### Example: the words are those of a shell

- **GIVEN** 400 random texts made of letters, `=`, `~`, `/`, `-`, spaces, tabs, no-break spaces, quotes and backslashes, from a fixed seed
- **WHEN** each is read as the default arguments of Orca
- **THEN** every text that is not refused gives the same arguments as `/bin/sh` makes of it, and at least 100 are not refused

#### Scenario: Permission bypass in the arguments

- **WHEN** the default arguments of Orca turn permission prompts off
- **THEN** that is imported as a separate request and removed from the arguments

##### Example: bypass is separated

- **GIVEN** the default arguments `--dangerously-skip-permissions --model opus --permission-mode bypassPermissions`
- **WHEN** the settings are read
- **THEN** the arguments are `--model`, `opus` and the import requests permission bypass


<!-- @trace
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Local projects are imported

Logos SHALL import the projects of Orca that are folders on this Mac and are not hidden in Orca, in their order, and SHALL report how many projects were left out and why. An entry that is not an object, or that has no absolute path as text, SHALL be left out as one without a usable folder.

#### Scenario: Local and remote projects

- **WHEN** Orca holds projects on this Mac, projects on other machines and hidden projects
- **THEN** only the visible ones on this Mac are imported

##### Example: local, remote and hidden projects

- **GIVEN** projects `/work/a` named `A`, `/work/b` with host `local`, one with an SSH connection, one with host `ssh:box`, `/work/c` that is hidden, the number 42, and one whose path is an object
- **WHEN** the settings are read
- **THEN** the projects are `/work/a` named `A` and `/work/b` named `b`, and 2 remote projects, 1 hidden project and 2 without a usable folder are reported as not imported


<!-- @trace
source: idd-130-fix1
updated: 2026-12-27
code:
  - Sources/LogoSwitch/PermissionBypass.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/GeneralSettings.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Models/TerminalConfig.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Services/SettingsPersistence.swift
  - Sources/Logos/Terminal/TerminalThemeApplier.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaLocations.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaTerminalThemes.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaFixture.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/GeneralSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalAppearanceTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: Changes are previewed before anything is applied

Logos SHALL show the current and the new value of every setting the import would change, and SHALL change nothing until the user applies the preview. Values equal to the current ones SHALL NOT be listed, and the two values of a listed change SHALL NOT read the same: arguments are quoted where their boundaries would be unclear, palettes of one name say how many colors differ, projects show their folder, and values that would still read the same are marked as different. A different program for `claude` restarts the open sessions once applied, and the preview SHALL say so. Every change SHALL be selected at first except permission bypass.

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

#### Scenario: Values that look alike

- **WHEN** the current and the new value differ only in a detail
- **THEN** the preview shows the detail

##### Example: arguments, palettes and projects

| Setting | Current | New | Shown as |
| ------- | ------- | --- | -------- |
| arguments | `--name`, `a`, `b` | `--name`, `a b` | `--name a b` and `--name 'a b'` |
| arguments | `--name` | `--name`, (an empty argument) | `--name` and `--name ''` |
| arguments | (none) | `None` | `(none)` and `None` |
| arguments | (none) | `(none)` | `(none)` and `'(none)'` |
| dark palette | (none) | a palette named `Logos colors` | `Logos colors` and `Logos colors (another value)` |
| dark palette | `Mine` | `Mine` with two other ANSI colors | `Mine` and `Mine, 2 colors differ` |
| projects | (none) | `/work/a` named `A` | `0` and `1: adds A (/work/a)` |

#### Scenario: Report after applying

- **WHEN** the preview has been applied
- **THEN** the settings that were not imported and their reasons are still shown, with the changes the user turned off

##### Example: report is kept

- **GIVEN** a preview with a line height change and a bold weight that is not imported
- **WHEN** the preview is applied
- **THEN** the import has finished and the report still lists the bold weight with its reason

##### Example: a change that was not selected

- **GIVEN** a preview with a line height change and a theme change that is turned off
- **WHEN** the preview is applied
- **THEN** the report lists the app theme as not selected

#### Scenario: Slot without a palette

- **WHEN** Orca is set to use no theme for a slot that has a palette in Logos
- **THEN** the preview offers to remove the palette

##### Example: palette is removed

- **GIVEN** Logos with a dark palette and no light one, and Orca settings with an empty theme for both slots
- **WHEN** the preview is applied
- **THEN** only the dark palette was listed, and Logos has no dark palette


<!-- @trace
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->

---
### Requirement: The import is applied completely or not at all

Logos SHALL prepare the new files completely before it replaces the first one, and SHALL change the settings in effect only after all files are replaced. When a file cannot be prepared or replaced, it SHALL put the files it replaced back and report the failure. When a file cannot be put back either, it SHALL name the files that hold imported values instead of saying that nothing was changed. A settings file that is a symbolic link SHALL be replaced where it leads, except that nothing is saved when it leads to a file of Orca or when two of the files lead to the same place. A replaced file SHALL keep its permissions and access list. Being killed between two replacements is not covered.

#### Scenario: Saving fails partway

- **WHEN** one of the settings files cannot be written
- **THEN** no change remains and the user sees that the import failed

##### Example: project list cannot be written

- **GIVEN** a preview with a line height change and a new project, and a project file that cannot be replaced
- **WHEN** the preview is applied
- **THEN** the import reports a failure, the line height is the previous one in memory and on disk, and the project list is unchanged

#### Scenario: Putting back fails too

- **WHEN** a file cannot be replaced and an earlier one cannot be put back
- **THEN** the user sees which files hold imported values

##### Example: terminal file stays behind

- **GIVEN** a preview with a line height change and a new project, a project file that cannot be replaced, and a terminal file that can be replaced only once
- **WHEN** the preview is applied
- **THEN** the import reports that `terminal.json` holds imported values, and the settings in effect are the previous ones

#### Scenario: Settings files that lead elsewhere

- **WHEN** a settings file of Logos is a link to a place that must not be written
- **THEN** the import fails and nothing is changed

##### Example: links to Orca and to one file

- **GIVEN** `terminal.json` and `general.json` that are links to one file
- **WHEN** a line height change is applied while that file belongs to Orca, or a line height and a theme change are applied while it does not
- **THEN** the import reports a failure, and the file and the settings in effect are unchanged

<!-- @trace
source: idd-130-fix2
updated: 2026-12-27
code:
  - Sources/LogoSwitch/RealPath.swift
  - Sources/Logos/App/WindowRoot.swift
  - Sources/Logos/Models/AdvancedSettings.swift
  - Sources/Logos/Models/ArgumentLines.swift
  - Sources/Logos/Models/OrcaImportModel.swift
  - Sources/Logos/Models/ProjectList.swift
  - Sources/Logos/Models/TerminalAppearance.swift
  - Sources/Logos/Services/SettingsBatch.swift
  - Sources/Logos/Views/MainArea/TerminalPaneView.swift
  - Sources/Logos/Views/Settings/AdvancedSettingsTab.swift
  - Sources/Logos/Views/Settings/OrcaImportView.swift
  - Sources/LogosOrcaImport/OrcaCommandLine.swift
  - Sources/LogosOrcaImport/OrcaProfileDatabase.swift
  - Sources/LogosOrcaImport/OrcaSettingName.swift
  - Sources/LogosOrcaImport/OrcaSettings.swift
  - Sources/LogosOrcaImport/OrcaSettingsFile.swift
  - Sources/LogosOrcaImport/OrcaSettingsReader.swift
  - Sources/LogosOrcaImport/OrcaStoredSettings.swift
  - Sources/LogosOrcaImport/OrcaValue.swift
  - Tests/LogosOrcaImportTests/OrcaCommandLineTests.swift
  - Tests/LogosOrcaImportTests/OrcaLocationsTests.swift
  - Tests/LogosOrcaImportTests/OrcaProfileDatabaseTests.swift
  - Tests/LogosOrcaImportTests/OrcaSettingsTests.swift
  - Tests/LogosOrcaImportTests/OrcaTerminalThemesTests.swift
  - Tests/LogosTests/AdvancedSettingsTests.swift
  - Tests/LogosTests/OrcaImportModelTests.swift
  - Tests/LogosTests/ProjectListTests.swift
  - Tests/LogosTests/TerminalConfigTests.swift
-->