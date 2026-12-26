# project-list Specification

## Purpose

Defines the saved list of project folders and how a user opens one. It exists so that switching between projects does not require finding the folder again.

## Requirements

### Requirement: Project folders are kept in an ordered list

Logos SHALL save an ordered list of project folders, each with a display name, and SHALL hold each folder at most once. Adding projects SHALL keep the existing entries and their order and append the new ones.

#### Scenario: Adding projects to an existing list

- **WHEN** projects are added and some of their folders are already in the list
- **THEN** existing entries keep their place and name, and only the new folders are appended

##### Example: one known and one new folder

- **GIVEN** a list with `/work/alpha` named `Alpha`
- **WHEN** `/work/alpha/` named `Renamed` and `/work/beta` named `Beta` are added
- **THEN** the list is `/work/alpha` named `Alpha`, then `/work/beta` named `Beta`, also after the list is loaded again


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
### Requirement: A project opens as the workspace

The File menu SHALL list the saved projects, and choosing one SHALL open its folder as the workspace, the same way Open Workspace does. The menu SHALL also add the folder that is open now and remove a project from the list, without touching the folder itself.

No executable check: the contents of the menu bar and the window are only observable in the running app; opening a folder as a workspace is covered by the workspace capability.

#### Scenario: Opening a project from the menu

- **WHEN** a user chooses a project under Open Project in the File menu
- **THEN** Logos shows that folder as its workspace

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