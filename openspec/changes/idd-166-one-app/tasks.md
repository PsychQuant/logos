## 1. One app

- [x] 1.1 Make `LogosBar` a library that Logos starts, without `LogosBarApp`; verification: `swift test`, with `BuildGraphDriftTests` and the red-line audit covering it
- [x] 1.2 [after: 1.1] Deliver "The shared login can be changed from anywhere"; verification: `SharedLoginTests` cover the example "icon and shortcut", `PanelInteractionTests` "where the panel opens", `PanelSmokeTests` "nothing runs before the panel opens" and "another app has the shortcut", `GeneralSettingsTests` "a file without the setting"
- [x] 1.3 [after: 1.2] Deliver "Quitting does not interrupt a change of the login"; verification: `SharedLoginTests` cover the example "what holds quitting back", `PanelSmokeTests` "a command that has ended meanwhile"
- [x] 1.4 [after: 1.2] Deliver "The panel names the sessions that share the login"; verification: `SessionStoreTests` cover the example "two of three"
- [x] 1.5 [after: 1.2] Deliver "Logos works without cswap"; verification: `PanelSmokeTests` cover the example "installed while the panel is open"
- [x] 1.6 [after: 1.1] Keep the changed "The shared bare Keychain entry is never mutated" and "The switcher restricts external commands to cswap" true for one app; verification: `RedLineScopeTests` and `CswapProcessTests`

## 2. The standalone app

- [x] 2.1 [after: 1.2] Deliver "Logos makes way for the standalone app"; verification: `SharedLoginTests` cover the example "one after the other"
- [x] 2.2 [after: 2.1] Deliver "The standalone app can be removed"; verification: `StandaloneSwitcherTests` cover the examples "what is offered" and "a busy app"
- [x] 2.3 [after: 1.2] Remove the app shell, the installer, their packaging and their CI job, and keep the interface tests in CI; verification: `make bundle`, and `swift test`

## 3. Documents

- [x] 3.1 [after: 2.3] Describe one app in `README.md`, `CLAUDE.md` and the design document; verification: content review against the menus and settings
