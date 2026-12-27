## Why

The fourth review of the Orca import (PsychQuant/logos#130) found corrections of the third round that inferred what had happened from equal values, and a few reports that were missing or named the wrong reason.

## What Changes

- A refused `claude` command takes its own arguments with it.
- Applying the padding sets only the direction that the preview shows as different.
- Reports: overrides without a theme are found by how they are used and not by their value; projects known under another name, and `repos` in the settings file, have their own reason.
- A preview without a difference can be finished.
- New settings files have no access list from their folder, and the project list is replaced as a whole.
- Only the custom themes in use leave the Orca database.

## Non-Goals

- Renaming projects that are in the list already.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `orca-settings-import`: reading, reporting, preview and saving
- `project-list`: how the list is saved
- `terminal-appearance`: numbers of lines outside the range

## Impact

- `Sources/LogosOrcaImport/`
- `Sources/Logos/Models/`, `Sources/Logos/Services/`, `Sources/Logos/Views/Settings/`
