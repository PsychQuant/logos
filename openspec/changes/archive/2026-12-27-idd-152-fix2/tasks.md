## 1. Conversations

- [x] 1.1 Deliver the changed "Logos knows the conversation of each pane"; verification: `SessionLaunchTests` cover the example "arguments by situation", `PaneSessionTests` a saved pane that was never used
- [x] 1.2 Deliver the changed "A conversation continues when its pane is shown"; verification: `PaneSessionTests` cover the examples "when the old one stays", "continuing after exit" and "going there inside claude"
- [x] 1.3 Look for a missed transcript again without waiting for a change; verification: `TranscriptReaderTests` check the delay after each miss

## 2. Projects and panes

- [x] 2.1 Deliver the changed "Project folders are kept in an ordered list" and "A project opens as the workspace"; verification: `SessionStoreTests` cover the examples "removing a project with a session" and "a workspace file that was repaired"
- [x] 2.2 Deliver the changed "The session working directory is the workspace's first folder"; verification: the same test checks the folder of the pane
- [x] 2.3 Deliver the changed "A tab can be split into panes"; verification: `PaneLayoutTests` cover the example "one beside two made equal"
- [x] 2.4 Deliver the changed "Auto-handle counts for each session"; verification: `AutoHandleEngineTests` cover two rules with different cooldowns

## 3. Example tests

- [x] 3.1 Start the tests of the examples from what the examples give, and check what is shown: accounts, shortcuts in the menus, settings folder, reports, exit codes, number of sessions and focus; verification: `swift test --filter LogosTests`
