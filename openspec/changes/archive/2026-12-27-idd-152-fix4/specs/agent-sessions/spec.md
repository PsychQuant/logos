## MODIFIED Requirements

### Requirement: Tabs can be added, closed, renamed, moved and reopened

A new tab SHALL go to the end of its project and become active. When the active tab is closed, the one to its right SHALL become active, or else the one to its left. A tab SHALL show the name the user gave it, or else the title `claude` gave its terminal; an empty name SHALL return it to that title. A closed tab SHALL be reopened at its former position with its panes, names and conversations. This SHALL work for the 20 tabs closed last in the project that is shown, the last closed first, until Logos quits.

#### Scenario: Closing and reopening

- **WHEN** a user closes tabs and reopens them
- **THEN** each returns to its place, starting with the one closed last

##### Example: closing two of three

- **GIVEN** the tabs `A`, `B`, `C` with `B` active
- **WHEN** `B` is closed, then `C`, then two tabs are reopened
- **THEN** `C` is active after the first step, `A` after the second, and the tabs are `A`, `B`, `C` with `B` active at the end

#### Scenario: Names and order

- **WHEN** a user renames or moves a tab
- **THEN** the tab bar and the sidebar show the new name and order

##### Example: name and position

- **GIVEN** the tabs `A`, `B`, `C`, where `claude` calls the terminal of `A` `Reading files`
- **WHEN** `A` is renamed to `Docs` and moved to the end, and then its name is cleared
- **THEN** the tabs are `B`, `C`, `Docs`, and after that `B`, `C`, `Reading files`

#### Scenario: Renaming a tab that is not shown

- **WHEN** the user renames a tab in the sidebar
- **THEN** only its name changes

##### Example: a tab of another project

- **GIVEN** `beta` is shown, and `alpha` has a tab that has not started
- **WHEN** that tab is renamed to `Docs` in the sidebar
- **THEN** it is called `Docs`, `beta` is still shown, and no `claude` started
