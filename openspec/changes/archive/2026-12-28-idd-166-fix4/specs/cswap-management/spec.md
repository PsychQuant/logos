## MODIFIED Requirements

### Requirement: Targeted account login

The panel SHALL offer login in place of switching for a relogin_required row, revalidate the selected full identity and pass only the verified slot to cswap login. A new account login SHALL be available even with an empty list, and SHALL then open the login form also when the management window shows another form. A successful command SHALL be followed by a fresh list before reporting restored sign-in.

#### Scenario: Relogin an expired row

- **WHEN** the user chooses account 4 and its identity still matches
- **THEN** the login targets slot 4, runs no switch and reports the verified post-login state

#### Scenario: A slot changed

- **WHEN** slot 4 now has a different email or organization
- **THEN** the operation stops before execution and requests a fresh selection

#### Scenario: The first login

- **WHEN** the panel has no account and the user asks for a new login
- **THEN** the management window shows the login form and runs nothing yet

##### Example: another form was open

- **GIVEN** an empty list and a management window that shows the version
- **WHEN** the user asks for a new login in the panel
- **THEN** the window shows the login form

##### Example: a command is running

- **GIVEN** an empty list and a management window that runs a command
- **WHEN** the user asks for a new login in the panel
- **THEN** the window comes to the front with that command, which goes on

##### Example: the accounts are read again after a command

- **GIVEN** a management window whose command has ended, while the accounts are read again
- **WHEN** the user asks for a new login in the panel
- **THEN** the window comes to the front, and shows the login form when the accounts have been read
