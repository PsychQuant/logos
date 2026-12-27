# agent-sessions Specification

## Purpose

Defines the `claude` sessions of an account: how projects, tabs and panes arrange them, and when each `claude` starts and ends. It exists so that several pieces of work can go on at once without a hidden one stopping or a closed one running on.

### Terms

- A **pane** hosts one `claude` in one folder. A **tab** holds one pane or several, split side by side or one above the other. A **project** is a folder of the project list and holds tabs.
- The **active** pane is the one that shortcuts, the status bar and new keyboard focus refer to.

## Requirements

### Requirement: The sessions of an account belong to that account

Every account SHALL have its own projects, tabs and panes, and a window SHALL show the sessions of its one account. Two windows of one account SHALL show the same project and tab, because they show the same sessions. Changing the account of a window SHALL show the sessions of the other account and SHALL leave the sessions of the first one as they are.

#### Scenario: A window changes its account

- **WHEN** a window that shows the sessions of one account is switched to another account
- **THEN** it shows the sessions of the other account, and those of the first keep running

##### Example: two accounts with one tab each

- **GIVEN** account A with a running tab `Fix login` and account B with a running tab `Section 2`
- **WHEN** the window of A is switched to B and back
- **THEN** it shows only `Section 2`, then only `Fix login`, and no `claude` was started or ended


<!-- @trace
source: idd-152-fix1
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: A session runs whether or not it is shown

A pane SHALL start its `claude` when it is shown for the first time, or, when none was found then, once imported settings say where it is or it is shown again, and SHALL keep the same `claude` and the same terminal from then on, also while its tab, its project or its window is not shown. When a window that shows the pane again has the same size, the terminal SHALL show what arrived in the meantime. While a session runs, Logos SHALL ask macOS not to slow it down in the background, and SHALL NOT keep the Mac from sleeping.

#### Scenario: Moving between tabs

- **WHEN** a user leaves a tab and returns to it
- **THEN** the `claude` of that tab is still the one that was started first

##### Example: three tabs, two visited

- **GIVEN** three tabs of which only the first was shown
- **WHEN** the second is shown, then the first again
- **THEN** one `claude` was started for the first and one for the second, none for the third, and none was ended

#### Scenario: Sessions in the background

- **WHEN** another app is in front, or no window is open
- **THEN** Logos goes on at full speed for as long as a session runs

##### Example: one session

- **GIVEN** one session
- **WHEN** its `claude` starts, and later ends
- **THEN** Logos asks not to be slowed down between the two, and at no other time

#### Scenario: Two windows with one account

- **WHEN** two windows show the same pane
- **THEN** the terminal is in the window that showed it last, and the other says so and can take it back

##### Example: the terminal moves

- **GIVEN** a pane shown in window 1
- **WHEN** window 2 shows it and window 1 then takes it back
- **THEN** it is in window 2, then in window 1, and its `claude` was started once


<!-- @trace
source: idd-152-fix6
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Closing a session ends its claude

Closing a pane, a tab or a project's sessions SHALL end every `claude` in it, ask it to stop first and force it when it is still there five seconds later, and give back its share of the account's gateway. Sessions of one account SHALL share one gateway, which stops with the last of them. Closing one whose `claude` runs SHALL ask first; closing one that has not started or has ended SHALL NOT. A `claude` that cannot be ended SHALL still count as running, and none SHALL start in its pane until it is gone. Quitting Logos SHALL end all sessions, and SHALL take ten seconds at most, or five when none runs. A pane whose `claude` ends by itself SHALL say so, with the exit code when it is not zero, or that a signal ended it. Escape SHALL then close that pane, like its Close button, and not the window.

#### Scenario: Closing a running session

- **WHEN** the user closes a pane whose `claude` runs and confirms
- **THEN** that `claude` ends and the pane is gone

##### Example: one of two panes

- **GIVEN** a tab with two running panes of an account with a gateway
- **WHEN** the first pane is closed and then the tab
- **THEN** the first `claude` was asked to stop and the gateway stayed, then the second was asked to stop and the gateway was given back

##### Example: when closing asks

| State of the panes | Asks first |
| ------------------ | ---------- |
| running | yes |
| not started | no |
| ended | no |
| one ended, one running | yes |

#### Scenario: claude does not react

- **WHEN** a `claude` is still there five seconds after it was asked to stop
- **THEN** it is forced to stop

##### Example: a process that ignores the request

- **GIVEN** a process that ignores the request to stop
- **WHEN** its pane is closed
- **THEN** the process is gone after the time allowed

#### Scenario: claude ends by itself

- **WHEN** the process of a pane ends without being asked to
- **THEN** the exit code that is shown and logged is the one the process gave

##### Example: exit codes and a signal

| The process | Exit code |
| ----------- | --------- |
| `exit 0` | 0 |
| `exit 1` | 1 |
| `exit 143` | 143 |
| `kill -9` on itself | none |


<!-- @trace
source: idd-152-fix6
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Tabs can be added, closed, renamed, moved and reopened

A new tab SHALL go to the end of its project and become active. When the active tab is closed, the one to its right SHALL become active, or else the one to its left. A tab SHALL show the name the user gave it, or else the title `claude` gave its terminal; an empty name SHALL return it to that title. A closed tab SHALL be reopened at its former position with its panes, names and conversations. This SHALL work for the 20 tabs closed last in the project that is shown, the last closed first, until Logos quits.

#### Scenario: Closing and reopening

- **WHEN** a user closes tabs and reopens them
- **THEN** each returns to its place, starting with the one closed last

##### Example: closing two of three

- **GIVEN** the tabs `A`, `B`, `C` with `B` active
- **WHEN** `B` is closed, then `C`, then two tabs are reopened
- **THEN** `C` is active after the first step, `A` after the second, and the tabs are `A`, `B`, `C` with `B` active at the end

#### Scenario: Names and order

- **WHEN** a user renames or moves a tab
- **THEN** the tab bar and the sidebar show the new name and order

##### Example: name and position

- **GIVEN** the tabs `A`, `B`, `C`, where `claude` calls the terminal of `A` `Reading files`
- **WHEN** `A` is renamed to `Docs` and moved to the end, and then its name is cleared
- **THEN** the tabs are `B`, `C`, `Docs`, and after that `B`, `C`, `Reading files`

#### Scenario: Renaming a tab that is not shown

- **WHEN** the user renames a tab in the sidebar
- **THEN** only its name changes

##### Example: a tab of another project

- **GIVEN** `beta` is shown, and `alpha` has a tab that has not started
- **WHEN** that tab is renamed to `Docs` in the sidebar
- **THEN** it is called `Docs`, `beta` is still shown, and no `claude` started


<!-- @trace
source: idd-152-fix4
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: A tab can be split into panes

A pane SHALL be split to the right or downward, with the new pane active and working in the same folder. The border between two panes SHALL be movable between 10% and 90%. Closing a pane SHALL give its space to the pane or group beside it. All panes SHALL get the same area on request, also when that leaves each less than 10%, one pane SHALL fill the tab on request until that is undone, and focus SHALL move to the next pane, the previous one, or the nearest one in a direction.

#### Scenario: Splitting and closing

- **WHEN** panes are split and closed
- **THEN** the remaining panes fill the tab

##### Example: three panes to two

- **GIVEN** pane `1`, split to the right into `1` and `2`, with `2` split downward into `2` and `3`
- **WHEN** `2` is closed
- **THEN** `1` has the left half, `3` the right half, and `3` is active

#### Scenario: Sizes

- **WHEN** a border is moved
- **THEN** neither side gets smaller than a tenth of both

##### Example: border positions

| Moved to | Result |
| -------- | ------ |
| 0.3 | 0.3 |
| 0.02 | 0.1 |
| 0.99 | 0.9 |

##### Example: three in a row made equal

- **GIVEN** pane `1` beside the group of `2` and `3`, all split to the right
- **WHEN** the panes are made equal
- **THEN** each has a third of the width

##### Example: one beside two made equal

- **GIVEN** pane `1` on the left, and `2` above `3` on the right
- **WHEN** the panes are made equal
- **THEN** `1` has a third of the width, and each has a third of the area

#### Scenario: Moving focus

- **WHEN** focus is moved in a direction
- **THEN** it goes to the nearest pane there, and stays when there is none

##### Example: four panes in a square

- **GIVEN** the panes top left `1`, top right `2`, bottom left `3` and bottom right `4`, with `1` active
- **WHEN** focus moves right, down, left, left
- **THEN** the active pane is `2`, `4`, `3`, `3`

#### Scenario: One pane fills the tab

- **WHEN** a pane fills the tab and another pane becomes active or is made by a split
- **THEN** all panes are shown again

##### Example: filling and splitting

- **GIVEN** the panes `1` and `2`, with `1` filling the tab
- **WHEN** `1` is split
- **THEN** three panes are shown


<!-- @trace
source: idd-152-fix2
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Shortcuts follow Orca

The menus SHALL offer these shortcuts, and each SHALL act on the active pane or tab of the front window.

#### Scenario: Shortcuts in the menus

- **WHEN** the user opens the menus
- **THEN** every action has the shortcut listed here

##### Example: the shortcuts

| Action | Shortcut |
| ------ | -------- |
| New tab | Cmd+T |
| Close pane, and the tab with its last pane; without a pane, the window | Cmd+W |
| Close window | Shift+Cmd+W |
| Reopen closed tab | Shift+Cmd+T |
| Rename tab | Cmd+R |
| Next tab, previous tab | Shift+Cmd+], Shift+Cmd+[ |
| Tab 1 to 9 | Ctrl+1 to Ctrl+9 |
| Split right, split down | Cmd+D, Shift+Cmd+D |
| Next pane, previous pane | Cmd+], Cmd+[ |
| Pane in a direction | Option+Cmd+arrow |
| Fill the tab with a pane | Shift+Cmd+Return |


<!-- @trace
source: idd-152-multi-session
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: The status bar and usage window describe the sessions

The model, context and cost in the status bar SHALL be those of the active pane. Sessions of one account SHALL NOT overwrite each other's context size. The usage window SHALL mark an account as in use with the number of its running sessions, and SHALL NOT mark one without any. The script that reports the size of the context window belongs to Logos, which SHALL bring it up to date when it differs; the user changes the status line in the settings of `claude`, which Logos leaves alone when it finds one.

#### Scenario: Two sessions of one account

- **WHEN** two sessions of an account report different context sizes
- **THEN** each pane has its own

##### Example: 200,000 and 1,000,000

- **GIVEN** a session that reported a context of 200,000 and one that reported 1,000,000, both of one account
- **WHEN** the context size of each is read
- **THEN** it is 200,000 for the first and 1,000,000 for the second

#### Scenario: Accounts in use

- **WHEN** sessions start and end
- **THEN** the number in the usage window follows

##### Example: counting

- **GIVEN** account A with two running panes and one that has not started, and account B with an ended pane
- **WHEN** the usage window counts
- **THEN** it shows 2 for A and none for B, and 1 for A after one of its panes is closed


<!-- @trace
source: idd-152-fix5
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Removing an account ends its sessions first

Before an account is removed, Logos SHALL end its sessions, then stop its gateway, then remove it. No session SHALL start in the account meanwhile. When a session cannot be ended or the removal cannot be saved, the account and its tabs SHALL remain.

#### Scenario: An account with running sessions

- **WHEN** a user removes an account that has running sessions
- **THEN** they end before the folder of the account is deleted

##### Example: order of the steps

- **GIVEN** an account with two running panes
- **WHEN** it is removed
- **THEN** the steps are: end both sessions, stop the gateway, remove the account

<!-- @trace
source: idd-152-multi-session
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Auto-handle counts for each session

The cooldown of an auto-handle rule and its runaway check SHALL count the answers in one session, so that sessions which show the same prompt at the same time each get an answer. A rule SHALL keep its cooldown when another rule answers. A rule that runs away in one session SHALL be switched off for all sessions, because the rule is what does not work.

#### Scenario: Auto-handle in several sessions

- **WHEN** a rule matches in several sessions
- **THEN** they do not count against each other, until the rule runs away in one of them

##### Example: four sessions and one

- **GIVEN** a rule that is switched off after three answers within 30 seconds
- **WHEN** four sessions show its prompt once each, and later one session shows it three times
- **THEN** all four get an answer and the rule stays on, and after the third answer in one session it is off for all

<!-- @trace
source: idd-152-fix2
updated: 2026-12-27
code:
  - README.md
-->