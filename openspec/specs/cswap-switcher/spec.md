# cswap-switcher Specification

## Purpose

Logos lets a macOS user compare Claude Code accounts and deliberately choose the login that every `claude` without an account of its own shares, through cswap. It presents their comparable usage limits, keeps changes of the login explicit, and works without any window.

## Requirements

### Requirement: Account list and usage comparison

On panel open and explicit refresh the switcher SHALL request cswap list --json. Only a successful schemaVersion 1 result with unique positive account numbers, complete identities and a consistent activeAccountNumber and active flags SHALL enable account actions. A null activeAccountNumber with no active rows is valid. A row identity SHALL include number, email and organizationUuid, including an empty organizationUuid for an individual account. The panel SHALL support filtering by number, email, alias or organization, distinguish matching emails across organizations and keep the shared login visible when filtered.

#### Scenario: Distinguish organizations

- **WHEN** accounts 2 and 7 have the same email and different organizations and the user searches for that email
- **THEN** both accounts remain distinguishable by number and organization
- **AND** selecting, filtering or sorting rows invokes no switch

#### Scenario: Unusable list

- **WHEN** cswap is missing, times out, exits with an error, returns an unsupported version or provides ambiguous identities or active flags
- **THEN** the panel identifies the failure, offers refresh and disables switching from any previous list

#### Scenario: Empty list

- **WHEN** a valid list contains no accounts
- **THEN** the panel explains that cswap has no accounts and offers no switch


<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
### Requirement: Weekly urgency and usage display

The panel SHALL display consumed percentages and local reset times for available fiveHour, sevenDay and scoped windows. Only valid current readings with usageStatus equal to ok SHALL be used. Missing readings SHALL appear as unknown. The panel SHALL offer original cswap order and weekly urgency order using Logos' existing weeklyRunway calculation at one common time. It SHALL rank the lowest remaining percentage points per hour first across weekly and scoped weekly windows, keep the input order for ties, and place unscored accounts last. The five-hour reading SHALL NOT affect weekly urgency.

#### Scenario: Compare known and unavailable windows

- **WHEN** the user orders the accounts by weekly urgency
- **THEN** the most constrained weekly window of each account determines its position
- **AND** a past reset ranks behind finite scores and ahead of missing scores

##### Example: Weekly urgency with ties and missing readings

| Input position | Weekly readings | Five-hour used | Score | Result position |
| --- | --- | --- | --- | --- |
| 1 | 50% used, 10 h left | 100% | 5 | 2 |
| 2 | 20% used, 10 h left and scoped 94% used, 3 h left | 10% | 2 | 1 |
| 3 | 75% used, 5 h left | 50% | 5 | 3 |
| 4 | unavailable | 0% | unknown | 5 |
| 5 | reset reached | 65% | infinity | 4 |


<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
### Requirement: Explicit recommendation preview

The switcher SHALL request a recommendation only on user action using cswap auto --once --dry-run --json. It SHALL parse version 1 JSON lines and associate a single valid dry-run switch event with a matching account number and email in the current list. A refresh or a completed switch SHALL invalidate the preview and discard any late result from the previous list. Neither the display order nor a suggestion SHALL cause an automatic switch.

#### Scenario: A suggested account differs from the first row

- **WHEN** the first row is account 2 and a successful dry-run event names account 7 with a matching email
- **THEN** the panel marks account 7 as the suggestion and keeps the current shared login unchanged

#### Scenario: No reliable recommendation

- **WHEN** the preview exits with code 2, code 3, or a malformed or unmatched result
- **THEN** the panel distinguishes no change needed, no eligible account, and unavailable recommendation respectively
- **AND** it clears the old suggestion without making the valid list unusable


<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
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

---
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

---
### Requirement: Distinguish absent five-hour quotas from unavailable readings

The panel SHALL omit the entire five-hour column, including its label, meter and reset text, when an accepted cswap usage object has a valid weekly reading and omits the fiveHour key. When the usage also says that a request of the account was rejected, a missing fiveHour key does not show that there is no such quota, and the column SHALL stay. The readings that are there SHALL count as usual. The remaining meters SHALL share the available width. It SHALL preserve valid zero readings and display unknown when a reported window lacks a valid utilization. A relogin_required account SHALL show a single sign-in notice in place of its meters.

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

- **WHEN** an account has no five-hour reading, and its weekly one is missing or the usage says that a request was rejected
- **THEN** the five-hour column stays and says that the reading is unknown

##### Example: what stays unknown

| Status | Usage |
| ------ | ----- |
| `ok` | `{}` |
| `ok` | `{"sevenDay":{"pct":null}}` |
| `ok` | `{"sevenDay":{"pct":44},"rejected":{"retryAfterS":60}}` |
| `unavailable` | `{"sevenDay":{"pct":44}}` |

---
### Requirement: The shared login can be changed from anywhere

Logos SHALL offer one panel for the login that every `claude` without an account of its own shares. The menu bar icon, the shortcut Control-Option-Command-L, the Window menu, the `system` account in the account list and a button in Settings SHALL open it, also when Logos has no window open. The icon and the shortcut SHALL close it again. A setting SHALL hide the icon and leave the other ways. When the shortcut belongs to another app, the panel SHALL say so and the other ways SHALL work, and Logos SHALL take the shortcut when an app has ended and it is free. The panel SHALL be called 共用登入 and SHALL say that it changes the login of the `system` account and of tools outside Logos, and not of the other accounts of Logos. In the panel the arrow keys SHALL move between the accounts that have an action, which the one in use has only when its login has expired, and Escape and Command-W SHALL close it without ending an operation. Logos SHALL run nothing of `cswap` before the panel is opened. Each opening SHALL read the accounts, except that one while they are being read waits for that reading, and one during an operation reads them when the operation ends, if the operation has not.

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

##### Example: keys in the panel

- **GIVEN** an open panel with an account to switch to
- **WHEN** the user presses the down arrow, then Escape
- **THEN** the account is selected and nothing is switched, and the panel is closed

##### Example: the panel is opened while a command asks

- **GIVEN** a management window that asks whether to run a command
- **WHEN** the user opens the panel and then refuses the command
- **THEN** the accounts are read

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

---
### Requirement: The panel names the sessions that share the login

While sessions of the `system` account run in Logos, the panel SHALL say how many, that Claude Code takes the new login by itself in about half a minute, and that it can ask first. A change of the shared login SHALL NOT end or restart a session, and SHALL NOT change the account of a window.

#### Scenario: Sessions of several accounts

- **WHEN** the panel is open while sessions run
- **THEN** it counts those of the `system` account only

##### Example: two of three

- **GIVEN** two running sessions of the `system` account and one of another account
- **WHEN** the panel asks for the number
- **THEN** it is 2, and 1 after one of the two has ended

---
### Requirement: Logos works without cswap

Logos SHALL start and work without `cswap`. The panel SHALL then say what `cswap` is for, show the command that installs it with a way to copy it, and link to its page. After the installation, refreshing SHALL be enough.

#### Scenario: cswap is missing

- **WHEN** the panel is opened and there is no `cswap`
- **THEN** it explains how to install it and offers no switch

##### Example: installed while the panel is open

- **GIVEN** a panel that found no `cswap`
- **WHEN** `cswap` is installed and the user refreshes
- **THEN** the panel shows the accounts

---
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

---
### Requirement: Logos makes way for the standalone app

While the standalone app Logos Switch starts or runs, Logos SHALL show no menu bar icon and SHALL NOT hold the shortcut, whichever of the two started first. The panel SHALL say so. When the standalone app has begun to start before Logos did, Logos SHALL make way as soon as macOS reports that it has started. When every copy of the standalone app has ended, or has not started 10 seconds after it began to, Logos SHALL take over both without a relaunch.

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
- **THEN** Logos still has no icon and no shortcut, and takes them back when the app has not started after 10 seconds

##### Example: another copy ends while it starts

- **GIVEN** two copies of the standalone app, of which one has begun to start
- **WHEN** the other one ends
- **THEN** Logos still has no icon and no shortcut

##### Example: Logos starts while it does

- **GIVEN** a Logos that has started after the standalone app had begun to
- **WHEN** the standalone app has started
- **THEN** Logos gives up its icon and shortcut

##### Example: it does not start after all

- **GIVEN** a standalone app that has begun to start
- **WHEN** nothing more is heard of it for 10 seconds
- **THEN** Logos has its icon and the shortcut again

---
### Requirement: The standalone app can be removed

When the standalone app is in one of the two Applications folders, Settings SHALL offer to move it to the Trash, name where it is, and ask first. Logos SHALL ask the running app to quit and SHALL NOT force it. When it does not quit, or one of the copies starts or runs again at the moment they would be moved, nothing SHALL be moved and Settings SHALL say why. The same holds when a copy starts and macOS does not say which one. Only the copies that the user agreed to and that are still there SHALL be moved, all at once. Whatever has been put in the place of one of them, a newer version included, is not such a copy. Apps with another identifier and copies in other places SHALL NOT be touched.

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

---
### Requirement: A Logos that a test starts leaves the shared login alone

A Logos that is started with `--settings-directory` SHALL NOT look for the `cswap` of the user, SHALL have no menu bar icon and no shortcut, and SHALL NOT look for the standalone app. Its panel SHALL then behave as without `cswap`. With `--cswap` and the absolute path of a program that is called `cswap` besides, it SHALL use that program instead, with the icon and the shortcut, so that the panel can be tried without changing a login. Logos runs that program as it runs `cswap` and cannot tell what it does: whoever starts Logos with it SHALL give a stand-in that changes no login. It SHALL NOT look for the standalone app then either. `--cswap` SHALL have no effect without `--settings-directory`.

#### Scenario: Trying the panel

- **WHEN** Logos is started with a settings folder of its own
- **THEN** it does not find the `cswap` of the user, and runs at most the stand-in that it was given

##### Example: what a start uses

| Arguments | cswap | Icon and shortcut |
| --------- | ----- | ----------------- |
| none | the one of the user | yes |
| `--cswap /fixture/cswap` | the one of the user | yes |
| `--settings-directory /tmp/try` | none | no |
| `--settings-directory /tmp/try --cswap /fixture/cswap` | `/fixture/cswap` | yes |
| `--settings-directory /tmp/try --cswap cswap` | none | no |
| `--settings-directory /tmp/try --cswap /fixture/other` | none | no |
