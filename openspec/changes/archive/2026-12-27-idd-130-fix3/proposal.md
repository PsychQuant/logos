## Why

The third review of the Orca import (PsychQuant/logos#130) found that checks which list the places a link can lead to, or the programs that start another one, are never complete, and a few smaller gaps.

## What Changes

- An import refuses to write a settings file that is a symbolic link, instead of judging where the link leads.
- A program that is not `claude` by its name is refused when its arguments look like those of a program that starts another one.
- Values that are only reported no longer leave the Orca database.
- Arguments that Orca has set to none can clear those of Logos; padding is imported one direction at a time.
- Color overrides without a theme are reported, and a preview can be applied with nothing selected.
- The automatic Option key goes by the selected input source, as in Orca.
- The specs state that a profile can lack the projects document.

## Non-Goals

- Following links when settings are imported.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `orca-settings-import`: reading, reporting, preview and saving
- `claude-launch-arguments`: a saved list that cannot be read, and arguments after `--`
- `project-list`: paths with a parent folder
- `terminal-appearance`: whole numbers of lines, and input methods

## Impact

- `Sources/LogosOrcaImport/`
- `Sources/Logos/Models/`, `Sources/Logos/Services/SettingsBatch.swift`, `Sources/Logos/Terminal/KeyboardLayout.swift`
- `Sources/Logos/Views/Settings/`, `Sources/Logos/App/WindowRoot.swift`
