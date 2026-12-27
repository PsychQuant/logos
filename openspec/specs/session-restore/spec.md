# session-restore Specification

## Purpose

Defines what Logos saves about the sessions and how each `claude` continues after a relaunch. It exists so that quitting Logos never costs the way back to a conversation.

## Requirements

### Requirement: The arrangement of sessions is saved

Logos SHALL save the projects, tabs, panes, sizes, names, active tab and pane, folders and conversations of every account in `sessions.json` after each change, and SHALL show the same arrangement after a relaunch. The file SHALL be replaced as a whole. Of a conversation it SHALL hold its id and the title `claude` gave it, and nothing that was said in it.

#### Scenario: Relaunch

- **WHEN** Logos quits and starts again
- **THEN** every account has the projects, tabs and panes it had

##### Example: an arrangement read back

- **GIVEN** an account with two projects, one of them with a renamed tab split at 0.3 and a second tab that is active
- **WHEN** the arrangement is saved and read back
- **THEN** it is equal to the one that was saved

#### Scenario: The account of the only window

- **WHEN** a window opens while no other window is open, at launch or later
- **THEN** it shows the account of the window that was used last, and a window that opens beside another one shows the default account

##### Example: the account used last

- **GIVEN** accounts A and B, and a window of B that was used after a window of A
- **WHEN** Logos quits and starts again
- **THEN** the first window shows B, and the sessions of A are kept

#### Scenario: Tabs that did not start yet

- **WHEN** Logos starts again
- **THEN** a tab shows the title its conversation had, although its `claude` was not started

##### Example: a title read back

- **GIVEN** a tab whose `claude` called the conversation `Fix login`
- **WHEN** Logos starts again, and later the pane goes to another conversation
- **THEN** the tab is called `Fix login` before anything starts, and after the change no longer

#### Scenario: A file that cannot be used

- **WHEN** `sessions.json` is damaged or was written by a newer Logos
- **THEN** Logos starts with no sessions, keeps that file under another name, and says so

##### Example: files that are kept

| Content of the file | Kept under another name |
| ------------------- | ----------------------- |
| half of a saved file | yes |
| version 99 | yes |
| (no file) | nothing to keep |

#### Scenario: The arrangement cannot be saved

- **WHEN** the file cannot be written
- **THEN** the sessions go on and the user is told once

##### Example: a folder that cannot be written

- **GIVEN** a settings folder that cannot be written
- **WHEN** two tabs are added
- **THEN** both exist and one message is shown


<!-- @trace
source: idd-152-multi-session
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Logos knows the conversation of each pane

Logos SHALL follow the conversation a pane is in, also after the user clears, resumes or branches it inside `claude`. It SHALL do so with settings given to that launch only, and SHALL NOT write to a settings file of the user. When the saved launch arguments contain `--settings`, which `claude` accepts once, Logos SHALL leave them as they are and know only the conversation `claude` started in. An id that the saved arguments give is that conversation, unless they also branch it. When the user asks for a new conversation, the saved arguments that name one SHALL be left out of that launch.

#### Scenario: A cleared conversation

- **WHEN** a user clears the conversation in a pane
- **THEN** the pane is in the new conversation, and so are the status bar and the saved arrangement

##### Example: a report from claude

- **GIVEN** a pane started in conversation `1111…`
- **WHEN** `claude` reports that it is in conversation `2222…`
- **THEN** the pane is saved with `2222…`, and a report that is not a conversation id changes nothing

#### Scenario: Arguments at launch

- **WHEN** a pane starts `claude`
- **THEN** the arguments name the conversation and ask for reports, unless the saved arguments decide that themselves

##### Example: arguments by situation

| Pane | Saved arguments | Conversation argument | Asks for reports |
| ---- | --------------- | --------------------- | ---------------- |
| new | (none) | `--session-id` with a new id | yes |
| with a conversation | (none) | `--resume` with its id | yes |
| new | `--settings`, `s.json` | `--session-id` with a new id | no |
| new | `--session-id`, `3333…` | (none added) | yes |
| with a conversation | `--continue` | (none added) | yes |
| with a conversation | `--resume=4444…` | (none added) | yes |
| with a conversation | `--settings`, `s.json`, `--session-id`, `5555…` | (none added) | no |


<!-- @trace
source: idd-152-multi-session
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: A conversation continues when its pane is shown

After a relaunch, a pane SHALL continue its conversation when it is shown for the first time, in the folder it had. A pane that never had a conversation SHALL start a new one. When a pane cannot continue, it SHALL stay where it is, say why, and offer to start a new conversation; it SHALL NOT start one by itself. A conversation SHALL run in one pane at a time, and a new one that cannot be started SHALL leave the pane with the one before.

#### Scenario: Panes after a relaunch

- **WHEN** a saved pane is shown for the first time
- **THEN** it continues, starts anew, or says why it cannot continue

##### Example: what happens to a saved pane

| Saved pane | Result |
| ---------- | ------ |
| conversation with a transcript | continues it |
| conversation that was never used, no transcript | starts a new one |
| conversation that was used, transcript is gone | says that the conversation no longer exists |
| the same conversation as a pane that already runs | says that it is open in another pane |
| folder is gone | says that the folder does not exist |

#### Scenario: claude has ended

- **WHEN** the `claude` of a pane has ended
- **THEN** the pane offers to continue the conversation, to start a new one, or to close

##### Example: continuing after exit

- **GIVEN** a pane whose `claude` ended in conversation `1111…`
- **WHEN** the user continues it, and in a second pane starts a new one
- **THEN** the first starts with `--resume` and `1111…`, the second with `--session-id` and a new id


<!-- @trace
source: idd-152-multi-session
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Users of an earlier version keep their workspace

When there is no `sessions.json`, Logos SHALL make a project with one session from the workspace that was opened last, for the account of the first window.

#### Scenario: First launch after the update

- **WHEN** Logos starts without `sessions.json`
- **THEN** the window shows the last workspace with one session

##### Example: one saved workspace

- **GIVEN** no `sessions.json` and `/work/alpha` as the last workspace
- **WHEN** Logos starts
- **THEN** there is one project, `/work/alpha`, with one tab of one pane in that folder

<!-- @trace
source: idd-152-multi-session
updated: 2026-12-27
code:
  - README.md
-->