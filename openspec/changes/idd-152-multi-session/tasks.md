## 1. Records

- [x] 1.1 Deliver "A tab can be split into panes": the tree of panes with its operations; verification: `PaneLayoutTests` cover the examples "three panes to two", "border positions", "three in a row made equal", "four panes in a square" and "filling and splitting"
- [x] 1.2 [after: 1.1] Deliver "Tabs can be added, closed, renamed, moved and reopened": the projects, tabs and panes of one account and their operations; verification: `AccountSessionsTests` cover the examples "closing two of three" and "name and position"
- [ ] 1.3 [after: 1.2] Deliver "The arrangement of sessions is saved": reading, writing and setting aside `sessions.json`; verification: `SessionStateFileTests` cover the examples "an arrangement read back", "files that are kept" and "a folder that cannot be written"

## 2. Running sessions

- [ ] 2.1 Deliver the launch arguments of "Logos knows the conversation of each pane": the arguments for a new and a continued conversation; verification: `SessionLaunchTests` cover the example "arguments by situation"
- [ ] 2.2 [after: 2.1] Deliver "A session runs whether or not it is shown" and "Closing a session ends its claude": an object per pane owns the terminal, the process, its share of the gateway and its usage, and views only show it; verification: `PaneSessionTests` cover the examples "three tabs, two visited", "the terminal moves", "one of two panes", "when closing asks" and "a process that ignores the request"
- [ ] 2.3 [after: 2.2] Deliver the reports of "Logos knows the conversation of each pane"; verification: `ConversationReportTests` cover the example "a report from claude"
- [ ] 2.4 [after: 1.3, 2.3] Deliver "A conversation continues when its pane is shown"; verification: `PaneSessionTests` cover the examples "what happens to a saved pane" and "continuing after exit"

## 3. Projects and windows

- [ ] 3.1 [after: 1.2] Deliver "Every project has its own file tree" and the changed "The session working directory is the workspace's first folder"; verification: `SessionStoreTests` cover the examples "one open file each" and "cwd for the resolved multi-root workspace"
- [ ] 3.2 [after: 2.2, 3.1] Deliver "The sessions of an account belong to that account" and the changed "A project opens as the workspace"; verification: `SessionStoreTests` cover the examples "two accounts with one tab each", "the second of two projects", "a new folder" and "one project in two accounts"
- [ ] 3.3 [after: 3.2, 1.3] Deliver "Users of an earlier version keep their workspace" and the changed "The last-opened workspace is restored across launches"; verification: `SessionStoreTests` cover the examples "one saved workspace" and "a project and another locator"

## 4. Views

- [ ] 4.1 [after: 3.2] Show the project sidebar, the tab bar, the split panes with movable borders, and the states of a pane; verification: visual check in the running app with two projects, three tabs and split panes: drawing, focus, typing and resizing after every move
- [ ] 4.2 [after: 4.1] Deliver "Shortcuts follow Orca"; verification: `SessionCommandTests` cover the example "the shortcuts", and a visual check that each works while a terminal has the focus

## 5. Accounts, usage and quitting

- [ ] 5.1 [after: 3.2] Deliver "The status bar and usage window describe the sessions"; verification: `StatusLineChannelTests` cover the example "200,000 and 1,000,000" and `SessionStoreTests` the example "counting"
- [ ] 5.2 [after: 3.2] Deliver "Removing an account ends its sessions first"; verification: `AccountRemovalTests` cover the example "order of the steps"
- [ ] 5.3 [after: 2.2, 1.3] Save the arrangement and end all sessions when Logos quits; verification: after quitting the running app, no `claude` or gateway it started is left
- [ ] 5.4 [after: 2.2] Deliver the changed "Changes are previewed before anything is applied"; verification: `SessionStoreTests` cover the example "another program"

## 6. Tests and documents

- [ ] 6.1 Deliver the changed "A headless smoke test asserts the critical lifecycle flow"; verification: `SettingsDirectoryTests` cover the example "the argument decides the folder", and `make smoke` passes
- [ ] 6.2 [after: 5.3] Continue real conversations: quit and relaunch the app with signed-in sessions, one of them cleared before; verification: each pane shows the conversation it was in
- [ ] 6.3 [after: 6.2] Update the design document (6, 7.3, 7.8, 10.7), `README.md` and `CHANGELOG.md`; verification: content review against the shipped behavior, and `swift test` passes on a clean checkout of the commits
