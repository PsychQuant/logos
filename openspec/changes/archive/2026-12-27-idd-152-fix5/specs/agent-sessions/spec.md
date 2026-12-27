## MODIFIED Requirements

### Requirement: A session runs whether or not it is shown

A pane SHALL start its `claude` when it is shown for the first time, or, when none was found then, once imported settings say where it is, and SHALL keep the same `claude` and the same terminal from then on, also while its tab, its project or its window is not shown. When a window that shows the pane again has the same size, the terminal SHALL show what arrived in the meantime. While a session runs, Logos SHALL ask macOS not to slow it down in the background, and SHALL NOT keep the Mac from sleeping.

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
