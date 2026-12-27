## 1. Tabs and projects

- [x] 1.1 Deliver the changed "Tabs can be added, closed, renamed, moved and reopened"; verification: `SessionTabClickTests` cover the example "a tab of another project"
- [x] 1.2 Deliver the changed "A project opens as the workspace"; verification: `SessionStoreTests` cover a folder that is not in the list, `ProjectListTests` the menu

## 2. Conversations

- [x] 2.1 Deliver the changed "Logos knows the conversation of each pane" and "A conversation continues when its pane is shown"; verification: `PaneSessionTests` cover the first message and an unknown conversation
- [x] 2.2 Deliver the changed "The arrangement of sessions is saved"; verification: `SessionStateFileTests` cover the example "files that are kept"

## 3. Example tests

- [x] 3.1 Check the keyboard focus, the drawn rows, the windows that are used and complete ids in the examples; verification: `swift test --filter LogosTests`
