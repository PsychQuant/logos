## Why

A Logos window hosts one `claude`. Working on a second project means leaving the first session, and quitting Logos loses the way back to every conversation. This is the second step toward the feature set of Orca (PsychQuant/logos#129), requested in PsychQuant/logos#152.

## What Changes

- An account can have many `claude` sessions at once, grouped by project, in tabs that can be split into panes. A session that is not shown keeps running, also when its window is closed.
- A sidebar lists the projects with their sessions.
- Each project has its own file tree and open files. This replaces the one workspace that all windows shared (PsychQuant/logos#98).
- Projects, tabs, panes and names are saved, and each `claude` continues its conversation after a relaunch.
- **BREAKING** Cmd+W closes the active pane instead of the window; Shift+Cmd+W closes the window. Closing a window no longer ends its sessions.
- A window still belongs to one account. Switching the account of a window shows the sessions of the other account and leaves the first ones running.

## Non-Goals

- Two accounts in one window. The owner decided against it: input could go to the wrong account.
- Creating worktrees, other agents, plain shells, SSH, editor and browser tabs. They are later steps of PsychQuant/logos#129; the saved format already has the level a worktree needs.
- Restoring the text a terminal showed. `claude` draws the conversation again when it continues.
- Custom shortcuts, and importing tabs from Orca.

## Capabilities

### New Capabilities

- `agent-sessions`: the sessions of an account, how tabs and panes arrange them, and when `claude` starts and ends
- `session-restore`: what is saved about the sessions and how each conversation continues

### Modified Capabilities

- `workspace`: a session keeps the folder it was made for, and the last workspace is only used when no sessions are saved
- `project-list`: opening a folder adds it to the list, and a project opens in the window it was chosen in
- `lifecycle-observability`: the smoke test uses its own settings folder
- `orca-settings-import`: another program for `claude` is used by new sessions, and open ones go on

## Impact

- New folders `Sources/Logos/Sessions` and `Sources/Logos/Views/Sessions`
- `Sources/Logos/Terminal/SwiftTermView.swift`, `Sources/Logos/Terminal/StreamTee.swift`, `Sources/Logos/Views/MainArea`, `Sources/Logos/Views/Sidebar`, `Sources/Logos/Views/ActivityBar`, `Sources/Logos/Views/StatusBar`, `Sources/Logos/Views/AccountSwitcher`, `Sources/Logos/Views/Usage`
- `Sources/Logos/App`, `Sources/Logos/Models/ProjectList.swift`, `Sources/Logos/Models/OrcaImportModel.swift`, `Sources/Logos/Services/FileWatcher.swift`, `Sources/Logos/Services/ClaudeUsageReader.swift`, `Sources/Logos/Services/StatusLineChannel.swift`, `Tests/LogosSmokeTests/SmokeTests.swift`
- New file `sessions.json` in the Logos settings folder
- No new package dependency
