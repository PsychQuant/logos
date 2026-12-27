## Why

The sixth review of PsychQuant/logos#152 found small gaps: a hidden pane missed that `claude` was found, projects had no order without an account, and tabs could be missing in the sidebar when the two files name a folder by different paths.

## What Changes

- A pane that found no `claude` tries again when it is shown again.
- Projects can be put in order without an account.
- A folder with several paths is one project.
- An empty file is no sign of a new conversation.
- The status bar shows a slow read although something changed again meanwhile.
- The notice about a workspace that cannot be read is over the content again.
- More damaged files are recognized, and the requirements say what Escape closes.

## Non-Goals

- Finding a conversation the user changed to inside `claude` right before Logos ended.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `agent-sessions`: Escape, and when a pane starts
- `session-restore`: damaged files and signs of a new conversation
- `project-list`: projects without an account and folders with several paths

## Impact

- `Sources/Logos/Sessions`, `Sources/Logos/Views`, `Sources/Logos/Services/ClaudeUsageReader.swift`
- `Tests/LogosTests`, `README.md`
