## MODIFIED Requirements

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
