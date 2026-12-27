## MODIFIED Requirements

### Requirement: A tab can be split into panes

A pane SHALL be split to the right or downward, with the new pane active and working in the same folder. The border between two panes SHALL be movable between 10% and 90%. Closing a pane SHALL give its space to the pane or group beside it. All panes SHALL get the same area on request, also when that leaves each less than 10%, one pane SHALL fill the tab on request until that is undone, and focus SHALL move to the next pane, the previous one, or the nearest one in a direction.

#### Scenario: Splitting and closing

- **WHEN** panes are split and closed
- **THEN** the remaining panes fill the tab

##### Example: three panes to two

- **GIVEN** pane `1`, split to the right into `1` and `2`, with `2` split downward into `2` and `3`
- **WHEN** `2` is closed
- **THEN** `1` has the left half, `3` the right half, and `3` is active

#### Scenario: Sizes

- **WHEN** a border is moved
- **THEN** neither side gets smaller than a tenth of both

##### Example: border positions

| Moved to | Result |
| -------- | ------ |
| 0.3 | 0.3 |
| 0.02 | 0.1 |
| 0.99 | 0.9 |

##### Example: three in a row made equal

- **GIVEN** pane `1` beside the group of `2` and `3`, all split to the right
- **WHEN** the panes are made equal
- **THEN** each has a third of the width

##### Example: one beside two made equal

- **GIVEN** pane `1` on the left, and `2` above `3` on the right
- **WHEN** the panes are made equal
- **THEN** `1` has a third of the width, and each has a third of the area

#### Scenario: Moving focus

- **WHEN** focus is moved in a direction
- **THEN** it goes to the nearest pane there, and stays when there is none

##### Example: four panes in a square

- **GIVEN** the panes top left `1`, top right `2`, bottom left `3` and bottom right `4`, with `1` active
- **WHEN** focus moves right, down, left, left
- **THEN** the active pane is `2`, `4`, `3`, `3`

#### Scenario: One pane fills the tab

- **WHEN** a pane fills the tab and another pane becomes active or is made by a split
- **THEN** all panes are shown again

##### Example: filling and splitting

- **GIVEN** the panes `1` and `2`, with `1` filling the tab
- **WHEN** `1` is split
- **THEN** three panes are shown

### Requirement: Auto-handle counts for each session

The cooldown of an auto-handle rule and its runaway check SHALL count the answers in one session, so that sessions which show the same prompt at the same time each get an answer. A rule SHALL keep its cooldown when another rule answers. A rule that runs away in one session SHALL be switched off for all sessions, because the rule is what does not work.

#### Scenario: Auto-handle in several sessions

- **WHEN** a rule matches in several sessions
- **THEN** they do not count against each other, until the rule runs away in one of them

##### Example: four sessions and one

- **GIVEN** a rule that is switched off after three answers within 30 seconds
- **WHEN** four sessions show its prompt once each, and later one session shows it three times
- **THEN** all four get an answer and the rule stays on, and after the third answer in one session it is off for all
