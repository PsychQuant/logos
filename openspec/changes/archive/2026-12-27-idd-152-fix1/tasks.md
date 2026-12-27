## 1. Conversations

- [x] 1.1 Deliver the changed "Logos knows the conversation of each pane": a pane with a conversation continues it whatever the saved arguments say, and what follows `--` is left alone; verification: `SessionLaunchTests` cover the example "arguments by situation"
- [x] 1.2 Deliver the changed "A conversation continues when its pane is shown"; verification: `PaneSessionTests` cover the examples "when the old one stays" and "going there inside claude"

## 2. Projects and windows

- [x] 2.1 Deliver the changed "Project folders are kept in an ordered list"; verification: `SessionStoreTests` cover the example "the last of three first"
- [x] 2.2 Deliver the changed "A project opens as the workspace" and "The last-opened workspace is restored across launches"; verification: `SessionStoreTests` cover the example "the folder of the launch" and picking an open workspace again
- [x] 2.3 Deliver the changed "The sessions of an account belong to that account" and "A tab can be split into panes"; verification: `SessionTabClickTests` cover the examples "two accounts with one tab each" and "the terminal moves" in real windows

## 3. Requirements for behavior that exists

- [x] 3.1 Write down "Auto-handle counts for each session" and the changed "Closing a session ends its claude"; verification: `AutoHandleEngineTests` cover the example "four sessions and one", `ProcessStatusTests` the example "exit codes and a signal"
- [x] 3.2 Correct `CHANGELOG.md` and `README.md`; verification: content review against the shipped behavior
