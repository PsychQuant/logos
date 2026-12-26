# claude-launch-arguments Specification

## Purpose

Defines the saved arguments Logos adds when it starts `claude`. It exists so that a user can keep a preferred model or mode without a wrapper script, while permission bypass stays behind its own switch.

## Requirements

### Requirement: Saved arguments are passed to claude in order

Logos SHALL save a list of extra arguments and SHALL pass them to `claude` in the saved order, each as one argument with no shell interpretation. The permission-bypass switch SHALL stay a separate setting and SHALL be the only way Logos turns permission prompts off: arguments that do so SHALL be removed until none is left, also when removing one brings the parts of another together. Showing the arguments in Settings SHALL NOT change them. An empty argument is written there as `""`.

#### Scenario: Extra arguments at launch

- **WHEN** Logos starts `claude` with saved extra arguments
- **THEN** the arguments follow the permission-bypass flag when that switch is on, and stand alone when it is off

##### Example: arguments with and without the bypass switch

| Bypass switch | Saved arguments | Arguments passed |
| ------------- | --------------- | ---------------- |
| off | `--model`, `opus` | `--model`, `opus` |
| on | `--model`, `opus` | `--dangerously-skip-permissions`, `--model`, `opus` |
| off | (none) | (none) |

#### Scenario: Bypass flag among the saved arguments

- **WHEN** a permission-bypass argument is saved as an extra argument
- **THEN** Logos leaves it out of the saved list

##### Example: bypass spelled three ways

- **GIVEN** the bypass switch is off
- **WHEN** the arguments `--dangerously-skip-permissions`, `--permission-mode`, `bypassPermissions`, `--permission-mode=bypassPermissions`, `--verbose` are saved
- **THEN** the saved list and the file hold only `--verbose`

##### Example: removal brings two parts together

- **GIVEN** the bypass switch is off
- **WHEN** the arguments `--permission-mode`, `--dangerously-skip-permissions`, `bypassPermissions`, `--verbose` are saved
- **THEN** the saved list is `--verbose`

#### Scenario: Arguments shown in Settings

- **WHEN** the saved arguments are shown as lines of text and nothing is edited
- **THEN** reading the text gives the same arguments

##### Example: lines and arguments

| Arguments | Text |
| --------- | ---- |
| `--name`, (an empty argument), `--verbose` | `--name`, `""` and `--verbose` on three lines |
| `--name`, `a b` | `--name` and `a b` on two lines |
| (none) | (nothing) |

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