## Why

The fourth review of PsychQuant/logos#152 found that renaming a tab in the sidebar also opened it, that choosing an open project in the File menu no longer read it again, and rare cases around new conversations and damaged files.

## What Changes

- Renaming a tab in the sidebar changes only its name.
- Choosing an open project in the File menu reads it again.
- A new conversation is saved from its first message on, and a pane whose conversation Logos does not know goes back to the saved arguments when a new one does not begin.
- A project that is not in the list leaves the sidebar with its last tab.
- A saved arrangement with one project twice, or with a pane without a size, counts as damaged.
- The requirements say what the sidebar shows at launch, how saved arguments are read, and what happens when only one of two files was saved.

## Non-Goals

- Knowing which options of `claude` take a value.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `agent-sessions`: renaming a tab that is not shown
- `session-restore`: damaged files, saved arguments and the start of a new conversation
- `project-list`: choosing an open project, and projects that are not in the list

## Impact

- `Sources/Logos/Sessions`, `Sources/Logos/Views/Sessions`, `Sources/Logos/App/WindowRoot.swift`
- `Tests/LogosTests`
