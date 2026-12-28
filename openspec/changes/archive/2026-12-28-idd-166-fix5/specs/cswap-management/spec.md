## MODIFIED Requirements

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
