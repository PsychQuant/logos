## Why

The fifth review of PsychQuant/logos#152 found that a new conversation could still be missed when Logos crashes at the right moment, and that some things no longer happened: a pane did not start when an import told where `claude` is, and the sidebar was empty without an account.

## What Changes

- The id of a new conversation is saved beside the one before, and looked up at the next start.
- A pane that found no `claude` starts when imported settings say where it is.
- Without an account, the sidebar lists the projects.
- A transcript that is moved is found with that change.
- A saved arrangement whose active pane is hidden counts as damaged.
- The requirements say that folders opened at launch are added to the projects, and what Logos does with its own status line script.

## Non-Goals

- Watching the target of a link to `projects`.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `agent-sessions`: when a pane starts, and the status line script
- `session-restore`: a new conversation at a crash, damaged files and links
- `project-list`: folders opened at launch, and the sidebar without an account

## Impact

- `Sources/Logos/Sessions`, `Sources/Logos/Views/Sessions`
- `Tests/LogosTests`
