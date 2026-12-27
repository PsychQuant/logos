## Purpose

Provide native discovery and interactive execution of cswap operations in Logos Switch without delegating credential entry to the application.

## ADDED Requirements

### Requirement: Targeted account login

The panel SHALL offer login in place of switching for a relogin_required row, revalidate the selected full identity and pass only the verified slot to cswap login. A new account login SHALL be available even with an empty list. A successful command SHALL be followed by a fresh list before reporting restored sign-in.

#### Scenario: Relogin an expired row

- **WHEN** the user chooses account 4 and its identity still matches
- **THEN** the login targets slot 4, runs no switch and reports the verified post-login state

#### Scenario: A slot changed

- **WHEN** slot 4 now has a different email or organization
- **THEN** the operation stops before execution and requests a fresh selection

### Requirement: Complete cswap management

The app SHALL expose all 32 public cswap 1.7.0 verbs plus version information using structured inputs. It SHALL limit arguments to each operation, validate required input, reject invalid selections and require explicit confirmation for destructive or sensitive changes. Passwords and access keys SHALL NOT be accepted as command arguments.

#### Scenario: Explicitly confirm risky operations

- **WHEN** the user selects purge or overwrite import but cancels
- **THEN** no change command runs

### Requirement: In-app interaction

The app SHALL run the selected executable directly in a dedicated interactive view, with user input, output, cancellation and completion handling. It SHALL NOT start a shell, save console contents or send automatic confirmations. Concurrent actions SHALL NOT replace an active interaction.

#### Scenario: Complete an interactive task

- **WHEN** the fake CLI issues a prompt and then exits
- **THEN** the view allows the user to respond and the app refreshes the list once without exposing the response in logs
