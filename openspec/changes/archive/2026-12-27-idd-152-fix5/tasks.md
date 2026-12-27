## 1. Conversations

- [x] 1.1 Deliver the changed "A conversation continues when its pane is shown"; verification: `PaneSessionTests` cover the example "after a crash"
- [x] 1.2 Deliver the changed "The arrangement of sessions is saved" and "Logos knows the conversation of each pane"; verification: `SessionStateFileTests` cover the example "files that are kept", `TranscriptReaderTests` a transcript that is moved

## 2. Panes and projects

- [x] 2.1 Deliver the changed "A session runs whether or not it is shown" and "The status bar and usage window describe the sessions"; verification: `SessionTabClickTests` cover a path that is imported
- [x] 2.2 Deliver the changed "A project opens as the workspace"; verification: `SessionTabClickTests` show the sidebar without an account

## 3. Example tests

- [x] 3.1 Start the examples about open files, choosing a project, renaming and damaged files from what they give; verification: `swift test --filter LogosTests`
