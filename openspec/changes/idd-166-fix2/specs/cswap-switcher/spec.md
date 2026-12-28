## MODIFIED Requirements

### Requirement: Deliberate shared login change

In the panel, only activating a named account's shared-login switch control SHALL initiate a change. The switcher SHALL re-read the list, compare the full target identity with the original selection and invoke cswap switch N --json at most once for that user action. It SHALL serialize changes across panel dismissal, reopening and repeated input. It SHALL neither launch cswap run nor alter Orca settings or restart a client. The management window SHALL also offer the choices of `cswap switch` that name no account. `cswap` then picks the account, so the confirmation SHALL say so and that every tool with the shared login is affected, and the list SHALL be read again afterwards.

#### Scenario: Switch by identity

- **WHEN** the user activates the switch for account 7 and a fresh list confirms the selected identity is still number 7 and inactive
- **THEN** the only mutating command is switch 7 --json
- **AND** a second click, panel dismissal or reopen during that operation cannot start another switch

#### Scenario: A stale selection cannot target another account

- **WHEN** a new list shows a different email or organization for number 7, the number has disappeared, or the account needs a new login by now
- **THEN** the switcher replaces the stale list and requests a new selection without switching

##### Example: the login has expired meanwhile

- **GIVEN** a panel that offers to switch to account 7
- **WHEN** the user picks it and the new list says `relogin_required` for it
- **THEN** no switch runs, and the row offers a new login instead

#### Scenario: Already active

- **WHEN** the new list confirms the selected account is already active
- **THEN** the panel reports the existing shared login and sends no switch command

#### Scenario: Leaving the choice to cswap

- **WHEN** the user picks a choice without an account in the management window
- **THEN** nothing runs before the user has agreed to let `cswap` pick the account

##### Example: choices without an account

| Choice | Command | The confirmation says that `cswap` picks |
| ------ | ------- | ---------------------------------------- |
| 下一個帳號 | `switch` | 下一個帳號 |
| 剩餘額度最多 | `switch --strategy best` | 剩餘額度最多的帳號 |
| 下一個可用帳號 | `switch --strategy next-available` | 下一個可用帳號 |

### Requirement: The shared login can be changed from anywhere

Logos SHALL offer one panel for the login that every `claude` without an account of its own shares. The menu bar icon, the shortcut Control-Option-Command-L, the Window menu, the `system` account in the account list and a button in Settings SHALL open it, also when Logos has no window open. The icon and the shortcut SHALL close it again. A setting SHALL hide the icon and leave the other ways. When the shortcut belongs to another app, the panel SHALL say so and the other ways SHALL work. The panel SHALL be called 共用登入 and SHALL say that it changes the login of the `system` account and of tools outside Logos, and not of the other accounts of Logos. Logos SHALL run nothing of `cswap` before the panel is opened.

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

#### Scenario: Settings of an earlier version

- **WHEN** Logos reads settings that were saved before this setting existed
- **THEN** the icon is shown and the other settings are kept

##### Example: a file without the setting

- **GIVEN** a `general.json` with the theme `light` and nothing about the icon
- **WHEN** Logos reads it
- **THEN** the icon is shown and the theme is `light`

### Requirement: Quitting does not interrupt a change of the login

While the shared login is being changed, or a command of the management window runs, Logos SHALL NOT quit, SHALL NOT end any session, and SHALL show what it waits for. A command counts from the moment the user has agreed to it until it has ended. Logos SHALL quit as usual otherwise, also while the management window asks whether to run a command, while the user picks a file for one, and while it reads the accounts again after one.

#### Scenario: Quitting during an operation

- **WHEN** the user quits Logos while an operation on the shared login is in progress
- **THEN** Logos stays open with its sessions and shows the operation

##### Example: what holds quitting back

| State | Quits | Shows |
| ----- | ----- | ----- |
| nothing in progress | yes | nothing |
| checking or switching the login | no | the panel |
| a command of the management window runs | no | the management window |
| the window asks whether to run a command | yes | nothing |
| the accounts are read again after a command | yes | nothing |

#### Scenario: The operation ends while its question is shown

- **WHEN** the operation ends before the user has answered the question in the management window
- **THEN** the question goes away, because there is nothing left to interrupt

##### Example: a command that has ended meanwhile

- **GIVEN** a running command and the question that appeared on quitting
- **WHEN** the command ends, and reading the accounts again takes long
- **THEN** the question is gone and quitting is possible at once, and the result is shown when the accounts are read

### Requirement: Logos makes way for the standalone app

While the standalone app Logos Switch starts or runs, Logos SHALL show no menu bar icon and SHALL NOT hold the shortcut, whichever of the two started first. The panel SHALL say so. When the standalone app has begun to start before Logos did, Logos SHALL make way as soon as macOS lists it. When every copy of the standalone app has ended, Logos SHALL take over both without a relaunch.

#### Scenario: The standalone app starts and ends

- **WHEN** the standalone app starts while Logos runs, and later ends
- **THEN** Logos gives up its icon and shortcut, and takes them back

##### Example: one after the other

- **GIVEN** Logos with an icon and the shortcut
- **WHEN** the standalone app starts, and then ends
- **THEN** there is no icon of Logos while it runs, and one again afterwards

##### Example: Settings opened while it starts

- **GIVEN** a standalone app that has begun to start and is not among the running apps yet
- **WHEN** the user opens Settings, which looks for it again
- **THEN** Logos still has no icon and no shortcut, and takes them back when the app has not started after 10 seconds and Settings looks again

##### Example: another copy ends while it starts

- **GIVEN** two copies of the standalone app, of which one has begun to start
- **WHEN** the other one ends
- **THEN** Logos still has no icon and no shortcut

##### Example: Logos starts while it does

- **GIVEN** a Logos that has started after the standalone app had begun to
- **WHEN** the standalone app has started
- **THEN** Logos gives up its icon and shortcut

### Requirement: The standalone app can be removed

When the standalone app is in one of the two Applications folders, Settings SHALL offer to move it to the Trash, name where it is, and ask first. Logos SHALL ask the running app to quit and SHALL NOT force it. When it does not quit, or one of the copies starts or runs again before they are moved, nothing SHALL be moved and Settings SHALL say why. Only the copies that the user agreed to and that are still there SHALL be moved, all at once. Apps with another identifier and copies in other places SHALL NOT be touched.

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

### Requirement: A Logos that a test starts leaves the shared login alone

A Logos that is started with `--settings-directory` SHALL NOT look for the `cswap` of the user, SHALL have no menu bar icon and no shortcut, and SHALL NOT look for the standalone app. Its panel SHALL then behave as without `cswap`. With `--cswap` and the absolute path of a program that is called `cswap` besides, it SHALL use that program instead, with the icon and the shortcut, so that the panel can be tried without changing a login. It SHALL NOT look for the standalone app then either. `--cswap` SHALL have no effect without `--settings-directory`.

#### Scenario: Trying the panel

- **WHEN** Logos is started with a settings folder of its own
- **THEN** nothing it does can change the login of the user

##### Example: what a start uses

| Arguments | cswap | Icon and shortcut |
| --------- | ----- | ----------------- |
| none | the one of the user | yes |
| `--cswap /fixture/cswap` | the one of the user | yes |
| `--settings-directory /tmp/try` | none | no |
| `--settings-directory /tmp/try --cswap /fixture/cswap` | `/fixture/cswap` | yes |
| `--settings-directory /tmp/try --cswap cswap` | none | no |
| `--settings-directory /tmp/try --cswap /fixture/other` | none | no |
