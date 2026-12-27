## Why

The review of PsychQuant/logos#152 found behavior that the issue asks for but that is missing, behavior that changed without a requirement, and cases in which a pane could lose its conversation.

## What Changes

- Projects can be put in another order in the sidebar.
- A pane continues its own conversation, also when the saved launch arguments name one. A new conversation that does not begin leaves the pane with the one before, and a pane says when its user goes to a conversation that runs in another pane.
- Picking an open workspace again reads it again, and cancelling the panel changes nothing.
- Starting Logos in a folder opens that folder as long as nothing is saved.
- The requirements say what two windows of one account show, what exit code is shown, how long quitting takes, how auto-handle counts, and that a window without a project starts no `claude`.

## Non-Goals

- Keeping the user from continuing one conversation in two panes from inside `claude`. Logos only says so.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `agent-sessions`: windows of one account, exit codes, quitting, equal panes and auto-handle
- `session-restore`: which conversation a pane starts with, and what stays when a new one does not begin
- `project-list`: the order of projects, and opening what is open already
- `workspace`: the folder Logos was started in

## Impact

- `Sources/Logos/Sessions`, `Sources/Logos/Views/Sessions`, `Sources/Logos/App`, `Sources/Logos/Models/ProjectList.swift`
- `Tests/LogosTests`
