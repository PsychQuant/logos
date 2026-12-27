## Why

The second review of PsychQuant/logos#152 found cases that the first repairs did not reach: a conversation could still be lost when Logos ends right after a new one was asked for, a workspace file that was repaired was not read again, and some behavior had no requirement.

## What Changes

- A pane that starts a new conversation is saved with the one before until there is a sign of the new one.
- A pane whose conversation was never used starts a new one, whatever the saved launch arguments name.
- The notice about a shared conversation stays for as long as both panes are in it.
- Picking a workspace again reads it again, also when it could not be read before.
- Removing a project ends no session when the list cannot be saved.
- Making panes equal gives each the same area, also in a mix of rows and columns.
- An auto-handle rule keeps its cooldown when another rule answers.

## Non-Goals

- Knowing before the start which conversation `claude --continue` picks.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `agent-sessions`: equal panes and the cooldown of auto-handle
- `session-restore`: what a pane is saved with while a new conversation begins, and what is known about `--continue`
- `project-list`: picking a workspace again, the sidebar, and a list that cannot be saved
- `workspace`: where a session works when the workspace file cannot be read

## Impact

- `Sources/Logos/Sessions`, `Sources/Logos/Views`, `Sources/Logos/Models`, `Sources/Logos/App/SettingsDirectory.swift`
- `Tests/LogosTests`
