## MODIFIED Requirements

### Requirement: Project folders are kept in an ordered list

Logos SHALL save an ordered list of project folders, each with a display name, and SHALL hold each folder at most once, also after loading a file that lists one twice. Adding projects SHALL keep the existing entries and their order and append the new ones. When the list cannot be saved, it SHALL stay as it was and the user SHALL be told.

#### Scenario: Adding projects to an existing list

- **WHEN** projects are added and some of their folders are already in the list
- **THEN** existing entries keep their place and name, and only the new folders are appended

##### Example: one known and one new folder

- **GIVEN** a list with `/work/alpha` named `Alpha`
- **WHEN** `/work/alpha/` named `Renamed` and `/work/beta` named `Beta` are added
- **THEN** the list is `/work/alpha` named `Alpha`, then `/work/beta` named `Beta`, also after the list is loaded again

#### Scenario: A folder listed twice in the file

- **WHEN** the saved file holds one folder twice
- **THEN** the first entry is kept

##### Example: duplicate in the file

- **GIVEN** a file with `/work/alpha` named `First`, `/work/beta` named `Beta` and `/work/alpha/` named `Second`
- **WHEN** the list is loaded
- **THEN** it is `/work/alpha` named `First`, then `/work/beta` named `Beta`

#### Scenario: The list cannot be saved

- **WHEN** a project is added and the file cannot be written
- **THEN** the list is unchanged and the failure is reported

##### Example: file that cannot be written

- **GIVEN** a list with `/work/alpha` whose file cannot be written
- **WHEN** `/work/beta` is added
- **THEN** adding fails and the list is `/work/alpha`

### Requirement: A project opens as the workspace

The File menu SHALL list the saved projects, and choosing one SHALL open its folder as the workspace, the same way Open Workspace does. The workspace is shared by all windows. The menu SHALL also add the folder that is open now and remove a project from the list, without touching the folder itself.

#### Scenario: Opening a project from the menu

- **WHEN** a user chooses a project under Open Project in the File menu
- **THEN** Logos shows that folder as its workspace

##### Example: the second of two projects

- **GIVEN** a workspace showing the folder of project `Alpha`, and a list of `Alpha` and `Beta`
- **WHEN** the action of the menu item `Beta` runs
- **THEN** the workspace shows the folder of `Beta`, and `Open Workspace` would show the same
