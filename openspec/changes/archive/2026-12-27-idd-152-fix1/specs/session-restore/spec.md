## MODIFIED Requirements

### Requirement: Logos knows the conversation of each pane

Logos SHALL follow the conversation a pane is in, also after the user clears, resumes or branches it inside `claude`. It SHALL do so with settings given to that launch only, and SHALL NOT write to a settings file of the user. When the saved launch arguments contain `--settings`, which `claude` accepts once, Logos SHALL leave them as they are and know only the conversation `claude` started in. Saved arguments that name a conversation SHALL count for a pane that has none of its own; an id they give is then its conversation, unless they also branch it. They SHALL be left out of a launch that continues the conversation of a pane or starts a new one on request. What follows `--` is a prompt and SHALL be passed on unchanged.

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
| new | `--settings`, `s.json`, `--session-id`, `5555…` | (none added) | no |

### Requirement: A conversation continues when its pane is shown

After a relaunch, a pane SHALL continue its conversation when it is shown for the first time, in the folder it had. A pane that never had a conversation SHALL start a new one. When a pane cannot continue, it SHALL stay where it is and say why; it SHALL NOT start another conversation by itself. When the conversation is gone or open elsewhere, it SHALL offer to start a new one; when its folder is gone, where no `claude` can start, it SHALL offer to try again. Logos SHALL NOT start a second `claude` in a conversation of the same account that runs in another pane, and SHALL say so in a pane whose user goes to such a conversation inside `claude`. A new conversation of which there is no sign when its `claude` ends SHALL leave the pane with the one before.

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
- **THEN** the pane says that the two lose each other's messages, until it goes to another one

##### Example: going there inside claude

- **GIVEN** two panes of one account in conversations `1` and `2`, and a pane of another account
- **WHEN** the second pane reports `1` and then `2` again, and the pane of the other account reports `1`
- **THEN** the second pane says so only while it is in `1`, and the pane of the other account never does
