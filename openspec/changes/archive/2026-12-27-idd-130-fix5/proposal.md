## Why

The fifth review of the Orca import (PsychQuant/logos#130) was the last one, with the agreement that only findings that damage data, expose content or import a wrong setting still block. Four did.

## What Changes

- When a file cannot be put back, its previous content is kept beside it and named.
- Whether a settings file is a link is decided on its copy, so that it cannot be exchanged in between.
- A folder is not accepted as the program for `claude`.
- The terminal settings are replaced as a whole when they are saved.
- The specs state that a selected change gets the value of the preview, and that saving outside an import follows links.

## Non-Goals

- The other findings of that review, which are tracked in issues of their own.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `orca-settings-import`: files that cannot be put back, and the program for `claude`
- `terminal-appearance`: how the settings are saved
- `project-list`: a list that is a link

## Impact

- `Sources/Logos/Services/SettingsBatch.swift`
- `Sources/Logos/Models/OrcaImportModel.swift`, `Sources/Logos/Models/TerminalConfig.swift`
- `Sources/Logos/Views/Settings/OrcaImportView.swift`
