## 1. Conversations

- [x] 1.1 Deliver the changed "A conversation continues when its pane is shown"; verification: `PaneSessionTests` cover the example "when the old one stays" with a title that comes first
- [x] 1.2 Deliver the changed "The arrangement of sessions is saved" and "Users of an earlier version keep their workspace"; verification: `SessionStateFileTests` cover a missing active project
- [x] 1.3 Look for a transcript only while its session runs, also where `claude` did not report it, and keep the values of other options; verification: `TranscriptReaderTests` and `SessionLaunchTests`

## 2. Projects

- [x] 2.1 Deliver the changed "The last-opened workspace is restored across launches"; verification: `SessionStoreTests` cover the example "another folder than the saved one"
- [x] 2.2 Deliver the changed "Project folders are kept in an ordered list" and "A project opens as the workspace"; verification: `ProjectListTests` check the menu without an account

## 3. Example tests

- [x] 3.1 Check what is shown in the examples about accounts in use, the account used last, focus and a repaired workspace file; verification: `swift test --filter LogosTests`
