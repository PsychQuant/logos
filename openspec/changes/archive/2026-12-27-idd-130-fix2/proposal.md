## Why

The second review of the Orca import (PsychQuant/logos#130) found that several corrections of the first round covered only the reported case, and that saving could follow a link into a file of Orca.

## What Changes

- Values of a wrong type stay in the Orca database and are dropped from the settings file.
- An import refuses to save through a link into Orca or two files into one place, and keeps permissions and access lists.
- The report also lists names that are only in the settings file, unusual containers, and changes the user turned off.
- The preview offers to remove a palette, and marks values that would read the same.
- Commands that start another program are refused by a closed list; everything else is taken as a shell would split it.
- Arguments, palettes and project folders survive saving and editing in every spelling.
- The specs state the shared color overrides of older Orca versions, the JSON5 notations, and the launch arguments of a UI test.

## Non-Goals

- Recognizing secrets that a user typed into an argument as plain text.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `orca-settings-import`: reading, reporting, preview and saving
- `claude-launch-arguments`: how arguments are written in Settings
- `project-list`: which paths are the same folder
- `terminal-appearance`: spellings of palette colors

## Impact

- `Sources/LogosOrcaImport/`, `Sources/LogoSwitch/RealPath.swift`
- `Sources/Logos/Models/`, `Sources/Logos/Services/SettingsBatch.swift`
- `Sources/Logos/Views/`, `Sources/Logos/App/WindowRoot.swift`
