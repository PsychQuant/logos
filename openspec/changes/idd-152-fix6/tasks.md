## 1. Panes and projects

- [x] 1.1 Deliver the changed "A session runs whether or not it is shown" and "Closing a session ends its claude"; verification: `SessionTabClickTests` cover a hidden pane and Escape
- [x] 1.2 Deliver the changed "A project opens as the workspace"; verification: `SessionStoreTests` cover a folder with another path

## 2. Conversations

- [x] 2.1 Deliver the changed "The arrangement of sessions is saved"; verification: `SessionStateFileTests` cover the example "files that are kept"
- [x] 2.2 Deliver the changed "A conversation continues when its pane is shown"; verification: `TranscriptReaderTests` cover an empty file, `SessionUsageModelTests` a slow read

## 3. Examples and documents

- [x] 3.1 Take the examples about tabs, a new folder and a shared conversation through real windows or the same path as the user; verification: `swift test --filter LogosTests`
- [x] 3.2 Say in `README.md` what Logos takes from Orca and which software it needs; verification: content review against `Package.swift`
