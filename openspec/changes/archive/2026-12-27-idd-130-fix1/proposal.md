## Why

The first review of the Orca import (PsychQuant/logos#130) found inputs it mishandled, failures it did not report, and behavior the specs did not state.

## What Changes

- An import replaces its files together, and says which files hold imported values when it cannot undo a failure. Ordinary settings are saved as before.
- Commands from Orca are split exactly as a shell would, or refused.
- Arguments that turn permission prompts off are removed completely.
- Everything that is not imported is reported, also after applying, and settings that can hold secrets are named as such.
- The preview tells look-alike values apart.
- Arguments, colors and projects are the same after loading as before saving.
- The specs state the behavior that follows Orca: blank settings files, older names, the automatic Option key.

## Non-Goals

- New settings to import.
- Recovering from being killed between two file replacements.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `orca-settings-import`: reading, reporting, preview and applying
- `terminal-appearance`: color spellings, the automatic Option key, and the app theme taking effect at once
- `project-list`: loading, failed saves, and an executable check for opening a project
- `claude-launch-arguments`: complete removal of bypass arguments, and lossless display

## Impact

- `Sources/LogosOrcaImport/`, `Sources/LogoSwitch/PermissionBypass.swift`
- `Sources/Logos/Models/`, `Sources/Logos/Services/SettingsPersistence.swift`, `Sources/Logos/Terminal/TerminalThemeApplier.swift`
- `Sources/Logos/Views/Settings/`, `Sources/Logos/App/WindowRoot.swift`
