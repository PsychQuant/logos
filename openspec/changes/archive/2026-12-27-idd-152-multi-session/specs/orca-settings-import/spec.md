## MODIFIED Requirements

### Requirement: Changes are previewed before anything is applied

Logos SHALL show the current and the new value of every setting the import would change, and SHALL change nothing until the user applies the preview. Values equal to the current ones SHALL NOT be listed, and the two values of a listed change SHALL NOT read the same: arguments are quoted where their boundaries would be unclear, palettes of one name say how many colors differ, projects show their folder, and values that would still read the same are marked as different. A different program for `claude` is used by the sessions that start after it was applied, and the preview SHALL say so. Every change SHALL be selected at first except permission bypass. Applying a change SHALL set only the values that the preview shows as different: other settings edited after the preview was built, also the other direction of the padding, keep their values, and a selected one gets the new value that the preview shows. A preview SHALL also be applicable with nothing selected or without any difference, which saves nothing and shows the report.

#### Scenario: Building the preview

- **WHEN** the Orca settings are read
- **THEN** the preview lists the differences and leaves the settings of Logos as they are

##### Example: preview of three differences

- **GIVEN** default Logos settings, and Orca settings with theme `light`, font size 13, line height 1.3 and a request for permission bypass
- **WHEN** the preview is built
- **THEN** it lists the theme, the line height and the permission bypass, with only the permission bypass not selected, and the Logos settings are unchanged

#### Scenario: Applying a selection

- **WHEN** the user applies the preview
- **THEN** the selected changes take effect and the others do not

##### Example: one change turned off

- **GIVEN** a preview with a theme change, a line height change and a permission bypass request
- **WHEN** the theme change is turned off and the preview is applied
- **THEN** the line height is changed, and the theme and the permission bypass are not

#### Scenario: Values that look alike

- **WHEN** the current and the new value differ only in a detail
- **THEN** the preview shows the detail

##### Example: arguments, palettes and projects

| Setting | Current | New | Shown as |
| ------- | ------- | --- | -------- |
| arguments | `--name`, `a`, `b` | `--name`, `a b` | `--name a b` and `--name 'a b'` |
| arguments | `--name` | `--name`, (an empty argument) | `--name` and `--name ''` |
| arguments | (none) | `None` | `(none)` and `None` |
| arguments | (none) | `(none)` | `(none)` and `'(none)'` |
| dark palette | (none) | a palette named `Logos colors` | `Logos colors` and `Logos colors (another value)` |
| dark palette | `Mine` | `Mine` with two other ANSI colors | `Mine` and `Mine, 2 colors differ` |
| projects | (none) | `/work/a` named `A` | `0` and `1: adds A (/work/a)` |

#### Scenario: Report after applying

- **WHEN** the preview has been applied
- **THEN** the settings that were not imported and their reasons are still shown, with the changes the user turned off

##### Example: report is kept

- **GIVEN** a preview with a line height change and a bold weight that is not imported
- **WHEN** the preview is applied
- **THEN** the import has finished and the report still lists the bold weight with its reason

##### Example: a change that was not selected

- **GIVEN** a preview with a line height change and a theme change that is turned off
- **WHEN** the preview is applied
- **THEN** the report lists the app theme as not selected

##### Example: nothing selected

- **GIVEN** a preview whose only change is the permission bypass, which is not selected
- **WHEN** the preview is applied
- **THEN** no settings file is written, and the report lists the permission bypass as not selected

#### Scenario: Projects that are known already

- **WHEN** Orca has another name for a folder that is in the list
- **THEN** the list keeps its name, and the report says how many projects this concerns

##### Example: one folder under another name

- **GIVEN** a list with `/work/a` named `Alpha` and `/work/b` named `B`, and the projects `/work/a` named `Work A` and `/work/b` named `B` in Orca
- **WHEN** the preview is built
- **THEN** it has no change, and the report says that 1 project is in the list under another name

#### Scenario: Slot without a palette

- **WHEN** Orca is set to use no theme for a slot that has a palette in Logos
- **THEN** the preview offers to remove the palette

##### Example: palette is removed

- **GIVEN** Logos with a dark palette and no light one, and Orca settings with an empty theme for both slots
- **WHEN** the preview is applied
- **THEN** only the dark palette was listed, and Logos has no dark palette

#### Scenario: Another program for claude

- **WHEN** the preview lists another program for `claude`
- **THEN** it says that open sessions keep the program they started with, and they do

##### Example: another program

- **GIVEN** a session that runs, and a preview with `/opt/claude-next` as the program
- **WHEN** the preview is applied and another session starts
- **THEN** the first session goes on, and the second runs `/opt/claude-next`
