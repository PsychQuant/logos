# terminal-appearance Specification

## Purpose

Defines the saved look and keyboard behavior of the terminal: font, spacing, cursor, colors, padding, scrollback and the Option key. It exists so that a terminal looks the same after a relaunch and so that settings from elsewhere have a place to land.

## Requirements

### Requirement: Terminal appearance is saved across launches

Logos SHALL save every terminal appearance setting when it changes and SHALL restore it at the next launch. A setting that the saved file lacks, or whose saved value is outside its allowed range, SHALL take its default without affecting the other settings. Every color the terminal shows SHALL be read back: six hexadecimal digits, with or without `#` and with spaces around them, also those of a palette. A palette with a color that cannot be read, or without 16 ANSI colors, is not set.

#### Scenario: Appearance survives a relaunch

- **WHEN** terminal settings are changed and the app is launched again
- **THEN** the terminal settings hold the changed values

##### Example: changed settings are read back

- **GIVEN** a terminal font size of 15, line height of 1.2, cursor shape `bar`, and scrollback of 5000 lines
- **WHEN** the settings are loaded again from the same folder
- **THEN** the font size is 15, the line height is 1.2, the cursor shape is `bar`, and the scrollback is 5000 lines

#### Scenario: Incomplete or damaged values fall back one at a time

- **WHEN** the saved file lacks a setting or holds a value outside its range
- **THEN** that setting takes its default and the remaining settings keep their saved values

##### Example: one missing and one out-of-range value

- **GIVEN** a saved file with font name `Monaco`, font size 9999, and no line height
- **WHEN** the settings are loaded
- **THEN** the font name is `Monaco`, the font size is 13, and the line height is 1

##### Example: colors without the number sign

- **GIVEN** a saved file with background ` abcdef ` and foreground `#12`
- **WHEN** the settings are loaded
- **THEN** the background is `#abcdef` and the foreground is `#d4d4d4`

##### Example: palette without number signs

- **GIVEN** a saved dark palette with background `010203` and the ANSI color ` abcdef `
- **WHEN** the settings are loaded
- **THEN** the palette is set, with `#010203` and `#abcdef` in their places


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
### Requirement: Default terminal appearance is unchanged

With no saved terminal settings, Logos SHALL present the terminal exactly as it did before these settings existed.

#### Scenario: First launch without saved terminal settings

- **WHEN** no terminal settings file exists
- **THEN** every terminal setting holds the value the terminal used before

##### Example: default values

- **GIVEN** an empty settings folder
- **WHEN** the terminal settings are created
- **THEN** the font is Menlo 13 at weight 400, the line height is 1, the cursor is a blinking opaque block, the padding is 8 by 8, the scrollback is 500 lines, Option acts as Meta, no palette is set, and the colors are `#1e1e1e` and `#d4d4d4`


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
### Requirement: A running terminal receives only the settings that changed

When terminal settings change, Logos SHALL apply the changed settings to the running terminal and SHALL NOT reapply the unchanged ones, because reapplying scrollback reflows the history and reapplying the cursor overrides a shape chosen by the program in the terminal.

#### Scenario: One setting changes while a terminal runs

- **WHEN** one terminal setting changes
- **THEN** only the group of settings it belongs to is applied

##### Example: changing the font size leaves scrollback and cursor alone

- **GIVEN** a terminal showing the default appearance
- **WHEN** the font size changes from 13 to 15
- **THEN** the font is applied, and the cursor, the scrollback, the colors, the line height and the Option key are not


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
### Requirement: The palette follows the appearance in effect

Logos SHALL use the light palette when the window is in light appearance and a separate light palette is turned on, and SHALL use the dark palette otherwise. When the selected slot holds no palette, Logos SHALL use its own background and foreground colors.

#### Scenario: Choosing the palette slot

- **WHEN** the terminal colors are resolved
- **THEN** the slot depends on the appearance and on the separate-light setting

##### Example: palette slot by appearance

| Appearance | Separate light palette | Slot |
| ---------- | ---------------------- | ---- |
| dark | off | dark |
| dark | on | dark |
| light | off | dark |
| light | on | light |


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
### Requirement: Option key behavior is selectable

Logos SHALL offer three behaviors for the Option key: act as Meta, type special characters, and automatic. Automatic SHALL act as Meta for the layouts U.S. and ABC, as in Orca, and type special characters for all others, which use Option to compose characters.

#### Scenario: Automatic Option key

- **WHEN** the Option key setting is automatic
- **THEN** the keyboard layout decides whether Option acts as Meta

##### Example: Option key by layout

| Setting | Keyboard layout | Option acts as Meta |
| ------- | --------------- | ------------------- |
| meta | `com.apple.keylayout.German` | yes |
| characters | `com.apple.keylayout.US` | no |
| automatic | `com.apple.keylayout.US` | yes |
| automatic | `com.apple.keylayout.ABC` | yes |
| automatic | `com.apple.keylayout.USInternational-PC` | no |
| automatic | `com.apple.keylayout.German` | no |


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
### Requirement: The app theme takes effect at once

When the app theme changes, in Settings or through an import, Logos SHALL show open windows in the new theme without a relaunch.

#### Scenario: Changing the theme

- **WHEN** the theme setting changes
- **THEN** views that read the theme are told about the change

##### Example: from dark to light

- **GIVEN** the theme `dark` and an observer that has read it
- **WHEN** the theme is set to `light`
- **THEN** the observer is notified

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