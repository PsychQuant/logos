## MODIFIED Requirements

### Requirement: Deliberate shared login change

In the panel, only activating a named account's shared-login switch control SHALL initiate a change. The switcher SHALL re-read the list, compare the full target identity with the original selection and invoke cswap switch N --json at most once for that user action. It SHALL serialize changes across panel dismissal, reopening and repeated input. It SHALL neither launch cswap run nor alter Orca settings or restart a client. The management window SHALL also offer the choices of `cswap switch` that name no account. `cswap` then picks the account, so the confirmation SHALL say so and that every tool with the shared login is affected, and the list SHALL be read again afterwards.

#### Scenario: Switch by identity

- **WHEN** the user activates the switch for account 7 and a fresh list confirms the selected identity is still number 7 and inactive
- **THEN** the only mutating command is switch 7 --json
- **AND** a second click, panel dismissal or reopen during that operation cannot start another switch

#### Scenario: A stale selection cannot target another account

- **WHEN** a new list shows a different email or organization for number 7 or the number has disappeared
- **THEN** the switcher replaces the stale list and requests a new selection without switching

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

### Requirement: Verified switch outcome

A switch request SHALL be followed by a fresh list after the child exits. The panel SHALL announce a completed change only for a successful version 1 response with switched true, matching to.number and to.email and a matching full active identity on readback. Any reason that such a response gives SHALL be accepted, except already-active, which contradicts it. An already-active result with matching readback SHALL be described as unchanged. The switcher SHALL distinguish a failed request from an unverified outcome, provide a way to refresh and never automatically retry or reverse a change. It SHALL NOT assert that running clients have reloaded their credentials.

#### Scenario: Confirmed change

- **WHEN** cswap returns switched true for account 7 and the next list confirms the same number, email and organization as active
- **THEN** the panel marks that account as the shared login and warns that clients can take time to notice

##### Example: reasons of a completed change

| Reason in the response | Outcome after a matching readback |
| ---------------------- | --------------------------------- |
| none | changed |
| `switched` | changed |
| `activated` | changed |
| `already-active` | unverified |

#### Scenario: Delayed or contradictory result

- **WHEN** a switch takes longer than 30 seconds, the response is malformed, or the next list fails or names a different identity
- **THEN** the panel withholds success and reports the pending or unverified state
- **AND** a still-running switch retains exclusive control until exit, followed by reconciliation

#### Scenario: Report a rejected change

- **WHEN** cswap rejects the change and a subsequent list confirms the previous login
- **THEN** the panel shows a failure with the confirmed previous login and does not submit another switch

### Requirement: The shared login can be changed from anywhere

Logos SHALL offer one panel for the login that every `claude` without an account of its own shares. The menu bar icon, the shortcut Control-Option-Command-L, the Window menu, the `system` account in the account list and a button in Settings SHALL open it, also when Logos has no window open. The icon and the shortcut SHALL close it again. A setting SHALL hide the icon and leave the other ways. When the shortcut belongs to another app, the panel SHALL say so and the other ways SHALL work. The panel SHALL be called 共用登入 and SHALL say that it changes the login of the `system` account and of tools outside Logos, and not of the other accounts of Logos. Logos SHALL run nothing of `cswap` before the panel is opened.

#### Scenario: Opening without a workspace

- **WHEN** the user opens the panel while Logos has no window
- **THEN** the user can compare the accounts, refresh and ask for a recommendation

##### Example: nothing runs before the panel opens

- **GIVEN** a Logos that has just started
- **WHEN** nothing is opened, and then the panel is
- **THEN** `cswap` ran no command before, and `list` once after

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

While the shared login is being changed, or a command of the management window runs, Logos SHALL NOT quit, SHALL NOT end any session, and SHALL show what it waits for. A command counts from the moment the user has agreed to it until it has ended. Logos SHALL quit as usual otherwise, also while the management window asks whether to run a command, and while it reads the accounts again after one.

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
- **WHEN** the command ends
- **THEN** the question is gone, the result is shown, and quitting is possible

### Requirement: Logos makes way for the standalone app

While the standalone app Logos Switch starts or runs, Logos SHALL show no menu bar icon and SHALL NOT hold the shortcut, whichever of the two started first. The panel SHALL say so. When the standalone app has ended, Logos SHALL take over both without a relaunch.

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

### Requirement: The standalone app can be removed

When the standalone app is in one of the two Applications folders, Settings SHALL offer to move it to the Trash, name where it is, and ask first. Logos SHALL ask the running app to quit and SHALL NOT force it. When it does not quit, or runs again before it is moved, nothing SHALL be moved and Settings SHALL say why. Only the copies that the user agreed to SHALL be moved. Apps with another identifier and copies in other places SHALL NOT be touched.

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
| a copy in the other Applications folder appeared | the copy that was agreed to | moved |

## ADDED Requirements

### Requirement: A Logos that a test starts leaves the shared login alone

A Logos that is started with `--settings-directory` SHALL NOT look for the `cswap` of the user, SHALL have no menu bar icon and no shortcut, and SHALL NOT look for the standalone app. Its panel SHALL then behave as without `cswap`. With `--cswap` and an absolute path besides, it SHALL use that program instead, with the icon and the shortcut, so that the panel can be tried without changing a login. `--cswap` SHALL have no effect without `--settings-directory`.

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
