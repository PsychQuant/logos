## Why

Logos is growing toward the feature set of Orca, an open-source agent manager (PsychQuant/logos#129). The first step (PsychQuant/logos#130) is letting an Orca user bring the settings Logos can honor along, so the terminal looks the same and the same projects are at hand from the first day.

## What Changes

- Logos reads the settings of the Orca profile in use on this Mac, read-only, and shows a preview of every value that would change, plus the settings it cannot bring along and why.
- Applying the preview changes the app theme, the terminal appearance, the `claude` executable and arguments, and the project list, all together or not at all.
- The terminal gains settings it lacks today: weight, line height, cursor shape, blink and opacity, dark and light palettes, padding, scrollback, and the Option key. The whole terminal appearance is now saved; today it is lost at quit.
- Logos gains saved extra arguments for `claude`, separate from the existing permission-bypass switch.
- Logos gains a project list, opened from the File menu.

## Non-Goals

- Settings for features Logos does not have yet (sidebar, worktrees, other agents, keyboard shortcuts, editor, chat). They belong to later phases of PsychQuant/logos#129 and are listed as not imported.
- Writing anything back to Orca, or keeping the two apps in sync after the import.
- Importing secrets: tokens, cookies and environment variables stay in Orca.
- Copying the Orca database before reading it. A copy would hold every secret the original holds.
- Changing SwiftTerm. What its public interface cannot do (a separate bold weight, one Option key acting as Meta) is reported as not imported.

## Capabilities

### New Capabilities

- `terminal-appearance`: the saved look and keyboard behavior of the terminal, and how it reaches a running terminal
- `claude-launch-arguments`: saved arguments added when Logos starts `claude`
- `project-list`: the saved list of project folders and opening one of them
- `orca-settings-import`: reading Orca's settings, the preview, and applying it

### Modified Capabilities

(none)

## Impact

- New library target `Sources/LogosOrcaImport` and test target `Tests/LogosOrcaImportTests`, declared in `Package.swift` and `project.yml`
- `Sources/Logos/Models/TerminalConfig.swift`, `Sources/Logos/Models/AdvancedSettings.swift`, `Sources/Logos/Models/GeneralSettings.swift`
- `Sources/Logos/Terminal/TerminalThemeApplier.swift`, `Sources/Logos/Terminal/SwiftTermView.swift`, `Sources/Logos/Views/MainArea/TerminalPaneView.swift`
- `Sources/Logos/Views/Settings/`, `Sources/Logos/App/MainScene.swift`, `Sources/Logos/App/LogosApp.swift`
- Two new files in the Logos settings folder: `terminal.json` and `projects.json`
- System SQLite library (`SQLite3`); no new package dependency
