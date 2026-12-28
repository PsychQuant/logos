## MODIFIED Requirements

### Requirement: Distinguish absent five-hour quotas from unavailable readings

The panel SHALL omit the entire five-hour column, including its label, meter and reset text, when an accepted cswap usage object has a valid weekly reading and omits the fiveHour key. A usage object that says that its request was rejected is not accepted. The remaining meters SHALL share the available width. It SHALL preserve valid zero readings and display unknown when a reported window lacks a valid utilization. A relogin_required account SHALL show a single sign-in notice in place of its meters.

#### Scenario: Weekly-only account

- **WHEN** usage is ok with sevenDay at 44% and a scoped model at 20% but no fiveHour key
- **THEN** only the two weekly meters appear, with no replacement text for the omitted window

#### Scenario: Unknown and zero remain distinct

- **WHEN** the fiveHour field is present and pct is either null or 0
- **THEN** the field remains visible as unknown or 0% respectively

#### Scenario: Login is required

- **WHEN** account 4 has status relogin_required even if a last-known usage of 44% is available
- **THEN** the row displays 需重新登入 without stale usage bars

#### Scenario: The usage could not be read

- **WHEN** an account has no five-hour reading, and its weekly one is missing or the usage says that the request was rejected
- **THEN** the five-hour column stays and says that the reading is unknown

##### Example: what stays unknown

| Status | Usage |
| ------ | ----- |
| `ok` | `{}` |
| `ok` | `{"sevenDay":{"pct":null}}` |
| `ok` | `{"sevenDay":{"pct":44},"rejected":{"retryAfterS":60}}` |
| `unavailable` | `{"sevenDay":{"pct":44}}` |

### Requirement: The shared login can be changed from anywhere

Logos SHALL offer one panel for the login that every `claude` without an account of its own shares. The menu bar icon, the shortcut Control-Option-Command-L, the Window menu, the `system` account in the account list and a button in Settings SHALL open it, also when Logos has no window open. The icon and the shortcut SHALL close it again. A setting SHALL hide the icon and leave the other ways. When the shortcut belongs to another app, the panel SHALL say so and the other ways SHALL work, and Logos SHALL take the shortcut when an app has ended and it is free. The panel SHALL be called 共用登入 and SHALL say that it changes the login of the `system` account and of tools outside Logos, and not of the other accounts of Logos. Logos SHALL run nothing of `cswap` before the panel is opened.

#### Scenario: Opening without a workspace

- **WHEN** the user opens the panel while Logos has no window
- **THEN** the user can compare the accounts, refresh and ask for a recommendation

##### Example: nothing runs at the start

- **GIVEN** a Logos with a `cswap`
- **WHEN** it starts, opens a workspace and runs a session, and nobody opens the panel
- **THEN** `cswap` has run no command

##### Example: each opening reads the accounts once

- **GIVEN** a panel that has not been opened
- **WHEN** it is opened, and then closed and opened again with the icon and with the shortcut
- **THEN** `cswap` ran nothing before, and `list` once for each of the three

##### Example: where the panel opens

| Icon | Panel |
| ---- | ----- |
| in the menu bar | below it, inside the screen |
| none, or no room for it in the menu bar | in the middle, at the top |

#### Scenario: Hiding the icon

- **WHEN** the user hides the icon in Settings
- **THEN** the icon is gone at once and after a relaunch, and the shortcut still opens the panel

##### Example: icon and shortcut

| Setting | Standalone app runs | Icon | Shortcut |
| ------- | ------------------- | ---- | -------- |
| shown | no | yes | yes |
| hidden | no | no | yes |
| shown | yes | no | no |
| hidden | yes | no | no |

#### Scenario: Unavailable shortcut

- **WHEN** another application owns the shortcut
- **THEN** the panel opens in the other ways and says that the shortcut is unavailable

##### Example: another app has the shortcut

- **GIVEN** a shortcut that cannot be registered
- **WHEN** the panel is opened from the icon
- **THEN** it shows the accounts and the notice about the shortcut

##### Example: the other app ends

- **GIVEN** a Logos without the shortcut, because another app has it
- **WHEN** that app ends
- **THEN** Logos has the shortcut

#### Scenario: Settings of an earlier version

- **WHEN** Logos reads settings that were saved before this setting existed
- **THEN** the icon is shown and the other settings are kept

##### Example: a file without the setting

- **GIVEN** a `general.json` with the theme `light` and nothing about the icon
- **WHEN** Logos reads it
- **THEN** the icon is shown and the theme is `light`

### Requirement: The standalone app can be removed

When the standalone app is in one of the two Applications folders, Settings SHALL offer to move it to the Trash, name where it is, and ask first. Logos SHALL ask the running app to quit and SHALL NOT force it. When it does not quit, or one of the copies starts or runs again at the moment they would be moved, nothing SHALL be moved and Settings SHALL say why. Only the copies that the user agreed to and that are still there SHALL be moved, all at once. Whatever has been put in the place of one of them, a newer version included, is not such a copy. Apps with another identifier and copies in other places SHALL NOT be touched.

#### Scenario: Removing the standalone app

- **WHEN** the user agrees to move the standalone app to the Trash
- **THEN** it quits and is in the Trash, and Settings no longer offers it

##### Example: what is offered

| Found | Offered |
| ----- | ------- |
| in the Applications folder of the user | yes |
| in `/Applications` | yes |
| in another folder, such as a build | no |
| none | no |

#### Scenario: The standalone app does not quit

- **WHEN** the standalone app refuses to quit, for example during a login
- **THEN** it stays where it is and Settings says that it is busy

##### Example: a busy app

- **GIVEN** an app that is still running after it was asked to quit
- **WHEN** the time allowed is over
- **THEN** nothing was moved and the result is that it is busy

#### Scenario: Something changes while the app quits

- **WHEN** the standalone app is started again, or another copy appears, while Logos waits for it to quit
- **THEN** Logos moves nothing that runs, and nothing that the user was not asked about

##### Example: changes during the wait

| Meanwhile | Moved | Result |
| --------- | ----- | ------ |
| the same copy was started again | nothing | busy |
| one of two copies has begun to start again | nothing | busy |
| something else has taken its place | nothing | moved |
| a copy in the other Applications folder appeared | the copy that was agreed to | moved |
