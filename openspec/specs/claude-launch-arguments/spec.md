# claude-launch-arguments Specification

## Purpose

Defines the saved arguments Logos adds when it starts `claude`. It exists so that a user can keep a preferred model or mode without a wrapper script, while permission bypass stays behind its own switch.

## Requirements

### Requirement: Saved arguments are passed to claude in order

Logos SHALL save a list of extra arguments and SHALL pass them to `claude` in the saved order, each as one argument with no shell interpretation. The permission-bypass switch SHALL stay a separate setting and SHALL be the only way Logos adds the permission-bypass flag.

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
- **THEN** the saved list is `--verbose`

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