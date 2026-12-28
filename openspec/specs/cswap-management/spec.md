# cswap-management Specification

## Purpose

Provide native discovery and interactive execution of cswap operations in Logos without delegating credential entry to the application.

## Requirements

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

---
### Requirement: Complete cswap management

The app SHALL expose all 32 public cswap 1.7.0 verbs plus version information using structured inputs. It SHALL limit arguments to each operation, validate required input, reject invalid selections and require explicit confirmation for destructive or sensitive changes. No form SHALL have a field for a password or an access key. Text that is passed on to `claude` SHALL be refused when it looks like one.

#### Scenario: Explicitly confirm risky operations

- **WHEN** the user selects purge or overwrite import but cancels
- **THEN** no change command runs

#### Scenario: A key among the arguments for claude

- **WHEN** the user enters text for `claude` that contains a key or names one
- **THEN** the form is refused and nothing runs

##### Example: what looks like a key

| Text | Accepted |
| ---- | -------- |
| `--model` | yes |
| `--api-key` | no |
| `sk-ant-example` | no |
| `password=example` | no |
| `Authorization: Bearer example` | no |

#### Scenario: Complete the form

- **WHEN** a form for a named account is open before the accounts have been read for the first time
- **THEN** the accounts can be picked as soon as they are there

##### Example: the accounts arrive while a form is open

- **GIVEN** the form that removes an account, without an account to pick
- **WHEN** the list arrives with accounts 2 and 7
- **THEN** the same form offers both

---
### Requirement: In-app interaction

The app SHALL run the selected executable directly in a dedicated interactive view, with user input, output, cancellation and completion handling. It SHALL NOT start a shell, save console contents or send automatic confirmations. Concurrent actions SHALL NOT replace an active interaction. A click on a link in the view SHALL open it in the browser of the user when it is an HTTPS address without a user name or password, and SHALL do nothing otherwise. No link SHALL open without a click.

#### Scenario: Complete an interactive task

- **WHEN** the fake CLI issues a prompt and then exits
- **THEN** the view allows the user to respond and the app refreshes the list once without exposing the response in logs

#### Scenario: Click a link in the interaction

- **WHEN** the user clicks a link that a command has printed
- **THEN** only a plain HTTPS address opens in the browser

##### Example: what a click opens

| Link | Opens |
| ---- | ----- |
| `https://example.org/` | yes |
| `http://example.org/` | no |
| `https://` | no |
| `https://user:secret@example.org` | no |
| `javascript:void(0)` | no |
| `file:///tmp/example` | no |
