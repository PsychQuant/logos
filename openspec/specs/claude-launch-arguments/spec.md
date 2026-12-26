# claude-launch-arguments Specification

## Purpose

Defines the saved arguments Logos adds when it starts `claude`. It exists so that a user can keep a preferred model or mode without a wrapper script, while permission bypass stays behind its own switch.

## Requirements

### Requirement: Saved arguments are passed to claude in order

Logos SHALL save a list of extra arguments and SHALL pass them to `claude` in the saved order, each as one argument with no shell interpretation. The permission-bypass switch SHALL stay a separate setting and SHALL be the only way Logos turns permission prompts off: arguments that do so SHALL be removed until none is left, also when removing one brings the parts of another together, and also after a `--`, because that can be the value of the option before it. A saved list that cannot be read SHALL count as empty and SHALL NOT change the other settings in the same file. Showing the arguments in Settings SHALL NOT change them. Each argument is one line, exactly as it is; one that is empty, has a line break or starts with a double quote is written as a JSON string. Editing one line SHALL NOT change the arguments of the others.

#### Scenario: Extra arguments at launch

- **WHEN** Logos starts `claude` with saved extra arguments
- **THEN** the arguments follow the permission-bypass flag when that switch is on, and stand alone when it is off

##### Example: arguments with and without the bypass switch

| Bypass switch | Saved arguments | Arguments passed |
| ------------- | --------------- | ---------------- |
| off | `--model`, `opus` | `--model`, `opus` |
| on | `--model`, `opus` | `--dangerously-skip-permissions`, `--model`, `opus` |
| off | (none) | (none) |

#### Scenario: Bypass flag among the saved arguments

- **WHEN** a permission-bypass argument is saved as an extra argument
- **THEN** Logos leaves it out of the saved list

##### Example: bypass spelled three ways

- **GIVEN** the bypass switch is off
- **WHEN** the arguments `--dangerously-skip-permissions`, `--permission-mode`, `bypassPermissions`, `--permission-mode=bypassPermissions`, `--verbose` are saved
- **THEN** the saved list and the file hold only `--verbose`

##### Example: removal brings two parts together

- **GIVEN** the bypass switch is off
- **WHEN** the arguments `--permission-mode`, `--dangerously-skip-permissions`, `bypassPermissions`, `--verbose` are saved
- **THEN** the saved list is `--verbose`

#### Scenario: Arguments shown in Settings

- **WHEN** the saved arguments are shown as lines of text and nothing is edited
- **THEN** reading the text gives the same arguments

##### Example: lines and arguments

| Arguments | Text |
| --------- | ---- |
| `--name`, (an empty argument), `--verbose` | `--name`, `""` and `--verbose` on three lines |
| `--name`, `a b` | `--name` and `a b` on two lines |
| `""`, (an empty argument) | `"\"\""` and `""` on two lines |
| `two`, a line break and `lines`, as one argument | `"two\nlines"` |
| (none) | (nothing) |

#### Scenario: Saved list that cannot be read

- **WHEN** the settings file has something else than a list of texts under the name of the arguments
- **THEN** only the arguments are left out

##### Example: other settings are kept

- **GIVEN** a settings file with the gateway turned off, log level `debug`, and the text `--verbose` as the arguments
- **WHEN** the settings are loaded
- **THEN** the gateway is off, the log level is `debug`, and there are no extra arguments

<!-- @trace
source: idd-130-fix3
updated: 2026-12-27
code:
  - README.md
  - Package.swift
-->