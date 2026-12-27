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
| an active project that is not in it | yes |
| one project twice | yes |
| a pane without a size | yes |
| an active pane hidden by another one | yes |
| a conversation that is not an id | yes |
| one id for two borders | yes |
| (no file) | nothing to keep |

#### Scenario: The arrangement cannot be saved

- **WHEN** the file cannot be written
- **THEN** the sessions go on and the user is told once

##### Example: a folder that cannot be written

- **GIVEN** a settings folder that cannot be written
- **WHEN** two tabs are added
- **THEN** both exist and one message is shown


<!-- @trace
source: idd-152-fix6
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Logos knows the conversation of each pane

Logos SHALL follow the conversation a pane is in, also after the user clears, resumes or branches it inside `claude`. It SHALL do so with settings given to that launch only, and SHALL NOT write to a settings file of the user. When the saved launch arguments contain `--settings`, which `claude` accepts once, Logos SHALL leave them as they are and know only the conversation it started `claude` in. Saved arguments that name a conversation SHALL count for a pane that has none of its own; an id they give is then its conversation, unless they also branch it. When they let `claude` pick one, as `--continue` does, Logos SHALL know it from the report of `claude`, and without reports the pane SHALL start with the saved arguments again, as they are then. They SHALL be left out of a launch that continues the conversation of a pane, starts a new one on request, or starts one because that of the pane was never used. A transcript SHALL be looked for in the folders directly in `projects` of the account, where `claude` keeps those of sessions, and not deeper, where it keeps those of subagents. It SHALL be read there also through a link, because a user can keep `projects` elsewhere, and what changes behind the link SHALL be seen with the next change in the folder of the account; a path that a report gives SHALL be used only when it is in the folder of the account. What follows `--` is a prompt and SHALL be passed on unchanged. Logos does not know which other options take a value, so a word that is spelled like one of these arguments SHALL count as one.

#### Scenario: A cleared conversation

- **WHEN** a user clears the conversation in a pane
- **THEN** the pane is in the new conversation, and so are the status bar and the saved arrangement

##### Example: a report from claude

- **GIVEN** a pane started in conversation `1111…`
- **WHEN** `claude` reports that it is in conversation `2222…`
- **THEN** the pane is saved with `2222…`, and a report that is not a conversation id changes nothing

#### Scenario: Arguments at launch

- **WHEN** a pane starts `claude`
- **THEN** the arguments name the conversation and ask for reports, unless the saved arguments decide that for a pane without one

##### Example: arguments by situation

| Pane | Saved arguments | Conversation argument | Asks for reports |
| ---- | --------------- | --------------------- | ---------------- |
| new | (none) | `--session-id` with a new id | yes |
| with a conversation | (none) | `--resume` with its id | yes |
| new | `--settings`, `s.json` | `--session-id` with a new id | no |
| new | `--session-id`, `3333…` | (none added) | yes |
| new | `--continue` | (none added) | yes |
| with a conversation | `--continue` | `--resume` with its id, without `--continue` | yes |
| with a conversation | `--resume=4444…` | `--resume` with its id, without `--resume=4444…` | yes |
| with one that was never used | `--continue` | `--session-id` with a new id, without `--continue` | yes |
| new | `--settings`, `s.json`, `--session-id`, `5555…` | (none added) | no |


<!-- @trace
source: idd-152-fix5
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: A conversation continues when its pane is shown

After a relaunch, a pane SHALL continue its conversation when it is shown for the first time, in the folder it had. A pane that never had a conversation SHALL start a new one, or the one that the saved arguments name. When a pane cannot continue, it SHALL stay where it is and say why; it SHALL NOT start another conversation by itself. When the conversation is gone or open elsewhere, it SHALL offer to start a new one; when its folder is gone, where no `claude` can start, it SHALL offer to try again. Logos SHALL NOT start a second `claude` in a conversation that it knows to run in another pane of the same account. When it learns of that later, because the user goes there inside `claude` or because `claude` picked it for `--continue`, the pane SHALL say so for as long as both are in it. A pane that starts a new conversation SHALL be saved with the one before until there is a sign of the new one, which is a report of `claude` or a transcript that is not empty, which there is from the first message on, and not a title, so that nothing is lost when `claude` or Logos ends first. The id of the new one SHALL be saved beside it, and when there is a transcript of it at the next start, the pane SHALL be in the new one. When the user changes the conversation inside `claude` and Logos ends before it saw that, within a second or so, the pane is in the one before; the other can be reached with `/resume`.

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

#### Scenario: A new conversation that does not begin

- **WHEN** the user starts a new conversation in a pane and its `claude` ends at once, for example because of an argument it does not know
- **THEN** the pane is still about the conversation before, and continuing goes back to it

##### Example: when the old one stays

| Sign of the new conversation when `claude` ends | Conversation of the pane |
| ----------------------------------------------- | ------------------------ |
| none | the one before |
| a report | the new one |
| a transcript | the new one |

#### Scenario: Another pane is in the conversation

- **WHEN** the user goes to a conversation inside `claude` that runs in another pane
- **THEN** the pane says that the two lose each other's messages, until one of them goes to another one or ends

##### Example: going there inside claude

- **GIVEN** two panes of one account in conversations `1` and `2`, and a pane of another account
- **WHEN** the second pane reports `1` and then `2` again, and the pane of the other account reports `1`
- **THEN** the second pane says so only while it is in `1`, and the pane of the other account never does

#### Scenario: Logos ends while a new conversation begins

- **WHEN** Logos ends before it saw a sign of the new conversation of a pane
- **THEN** the pane is in the new one if there is a transcript of it, and in the one before otherwise

##### Example: after a crash

| Transcript of the new conversation | The pane continues |
| ---------------------------------- | ------------------ |
| yes | the new one |
| no | the one before |


<!-- @trace
source: idd-152-fix6
updated: 2026-12-27
code:
  - README.md
-->

---
### Requirement: Users of an earlier version keep their workspace

When there is no `sessions.json`, Logos SHALL make a project with one session from the workspace that was opened last, for the account of the first window. A settings folder given at launch starts without it, because that workspace belongs to the settings of the user.

#### Scenario: First launch after the update

- **WHEN** Logos starts without `sessions.json`
- **THEN** the window shows the last workspace with one session

##### Example: one saved workspace

- **GIVEN** no `sessions.json` and `/work/alpha` as the last workspace
- **WHEN** Logos starts
- **THEN** there is one project, `/work/alpha`, with one tab of one pane in that folder

<!-- @trace
source: idd-152-fix3
updated: 2026-12-27
code:
  - README.md
-->