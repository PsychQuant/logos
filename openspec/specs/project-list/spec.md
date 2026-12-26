# project-list Specification

## Purpose

Defines the saved list of project folders and how a user opens one. It exists so that switching between projects does not require finding the folder again.

## Requirements

### Requirement: Project folders are kept in an ordered list

Logos SHALL save an ordered list of project folders, each with a display name, and SHALL hold each folder at most once, also after loading a file that lists one twice. Paths that lead to one folder, through links or on a volume that ignores case, are the same folder. Adding projects SHALL keep the existing entries and their order and append the new ones. When the list cannot be saved, it SHALL stay as it was and the user SHALL be told.

#### Scenario: Adding projects to an existing list

- **WHEN** projects are added and some of their folders are already in the list
- **THEN** existing entries keep their place and name, and only the new folders are appended

##### Example: one known and one new folder

- **GIVEN** a list with `/work/alpha` named `Alpha`
- **WHEN** `/work/alpha/` named `Renamed` and `/work/beta` named `Beta` are added
- **THEN** the list is `/work/alpha` named `Alpha`, then `/work/beta` named `Beta`, also after the list is loaded again

#### Scenario: A folder listed twice in the file

- **WHEN** the saved file holds one folder twice
- **THEN** the first entry is kept

##### Example: duplicate in the file

- **GIVEN** a file with `/work/alpha` named `First`, `/work/beta` named `Beta` and `/work/alpha/` named `Second`
- **WHEN** the list is loaded
- **THEN** it is `/work/alpha` named `First`, then `/work/beta` named `Beta`

##### Example: one folder under three names

- **GIVEN** a file that lists a folder `Alpha`, a link to it, and the same folder as `ALPHA` on a volume that ignores case
- **WHEN** the list is loaded
- **THEN** only the first entry is left

#### Scenario: The list cannot be saved

- **WHEN** a project is added and the file cannot be written
- **THEN** the list is unchanged and the failure is reported

##### Example: file that cannot be written

- **GIVEN** a list with `/work/alpha` whose file cannot be written
- **WHEN** `/work/beta` is added
- **THEN** adding fails and the list is `/work/alpha`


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
### Requirement: A project opens as the workspace

The File menu SHALL list the saved projects, and choosing one SHALL open its folder as the workspace, the same way Open Workspace does. The workspace is shared by all windows. The menu SHALL also add the folder that is open now and remove a project from the list, without touching the folder itself.

#### Scenario: Opening a project from the menu

- **WHEN** a user chooses a project under Open Project in the File menu
- **THEN** Logos shows that folder as its workspace

##### Example: the second of two projects

- **GIVEN** a workspace showing the folder of project `Alpha`, and a list of `Alpha` and `Beta`
- **WHEN** the action of the menu item `Beta` runs
- **THEN** the workspace shows the folder of `Beta`, and `Open Workspace` would show the same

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