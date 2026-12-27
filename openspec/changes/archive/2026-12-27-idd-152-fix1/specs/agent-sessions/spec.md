## ADDED Requirements

### Requirement: Auto-handle counts for each session

The cooldown of an auto-handle rule and its runaway check SHALL count the answers in one session, so that sessions which show the same prompt at the same time each get an answer. A rule that runs away in one session SHALL be switched off for all sessions, because the rule is what does not work.

#### Scenario: Auto-handle in several sessions

- **WHEN** a rule matches in several sessions
- **THEN** they do not count against each other, until the rule runs away in one of them

##### Example: four sessions and one

- **GIVEN** a rule that is switched off after three answers within 30 seconds
- **WHEN** four sessions show its prompt once each, and later one session shows it three times
- **THEN** all four get an answer and the rule stays on, and after the third answer in one session it is off for all

## MODIFIED Requirements

### Requirement: The sessions of an account belong to that account

Every account SHALL have its own projects, tabs and panes, and a window SHALL show the sessions of its one account. Two windows of one account SHALL show the same project and tab, because they show the same sessions. Changing the account of a window SHALL show the sessions of the other account and SHALL leave the sessions of the first one as they are.

#### Scenario: A window changes its account

- **WHEN** a window that shows the sessions of one account is switched to another account
- **THEN** it shows the sessions of the other account, and those of the first keep running

##### Example: two accounts with one tab each

- **GIVEN** account A with a running tab `Fix login` and account B with a running tab `Section 2`
- **WHEN** the window of A is switched to B and back
- **THEN** it shows only `Section 2`, then only `Fix login`, and no `claude` was started or ended

### Requirement: Closing a session ends its claude

Closing a pane, a tab or a project's sessions SHALL end every `claude` in it, ask it to stop first and force it when it is still there five seconds later, and give back its share of the account's gateway. Sessions of one account SHALL share one gateway, which stops with the last of them. Closing one whose `claude` runs SHALL ask first; closing one that has not started or has ended SHALL NOT. A `claude` that cannot be ended SHALL still count as running, and none SHALL start in its pane until it is gone. Quitting Logos SHALL end all sessions, and SHALL take ten seconds at most, or five when none runs. A pane whose `claude` ends by itself SHALL say so, with the exit code when it is not zero, or that a signal ended it.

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

### Requirement: A tab can be split into panes

A pane SHALL be split to the right or downward, with the new pane active and working in the same folder. The border between two panes SHALL be movable between 10% and 90%. Closing a pane SHALL give its space to the pane or group beside it. All panes SHALL be made equal on request, also when that leaves each less than 10%, one pane SHALL fill the tab on request until that is undone, and focus SHALL move to the next pane, the previous one, or the nearest one in a direction.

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
