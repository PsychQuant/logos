## Why

The third review of PsychQuant/logos#152 found rare cases in which a pane could still lose its conversation or a saved project could start a `claude` that nobody asked for, and some behavior without a requirement.

## What Changes

- Only a report or a transcript is a sign of a new conversation, not a title.
- With `--workspace`, the saved project starts nothing before the asked one is shown.
- A session that has ended no longer looks for its transcript, and one that was moved is found.
- A project can be removed without an account, and the Search panel has its header back.
- A saved arrangement whose active project is missing counts as damaged.

## Non-Goals

- Undoing the end of sessions when the list can no longer be written after they ended.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `session-restore`: signs of a new conversation, damaged files and a settings folder given at launch
- `project-list`: what happens when the list cannot be saved, and removing without an account
- `workspace`: which project starts first

## Impact

- `Sources/Logos/Sessions`, `Sources/Logos/Views`, `Sources/Logos/App/WindowRoot.swift`, `Sources/LogosUsage/AccountRowView.swift`
- `Tests/LogosTests`
