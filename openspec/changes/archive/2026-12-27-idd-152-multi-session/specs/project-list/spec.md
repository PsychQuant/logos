## MODIFIED Requirements

### Requirement: A project opens as the workspace

The File menu and the sidebar SHALL list the saved projects, and choosing one SHALL show its sessions and its folder in the front window. A project without sessions SHALL get one when it is chosen. Open Workspace SHALL add the folder or workspace file it opens to the list and choose it; both need an account, because the sessions belong to one. A project SHALL be removed from the list without touching the folder itself; when it has tabs in any account, the user SHALL agree first, and it leaves the list after their sessions have ended.

#### Scenario: Opening a project from the menu

- **WHEN** a user chooses a project under Open Project in the File menu
- **THEN** Logos shows that folder as its workspace

##### Example: the second of two projects

- **GIVEN** a workspace showing the folder of project `Alpha`, and a list of `Alpha` and `Beta`
- **WHEN** the action of the menu item `Beta` runs
- **THEN** the workspace shows the folder of `Beta`, and `Beta` has one session

#### Scenario: Opening a folder that is not in the list

- **WHEN** a user opens a folder with Open Workspace
- **THEN** it is added to the list and shown

##### Example: a new folder

- **GIVEN** a list of `Alpha`
- **WHEN** `/work/beta` is opened, twice
- **THEN** the list is `Alpha`, `beta`, and `beta` has one session

#### Scenario: Removing a project with sessions

- **WHEN** a user removes a project that has sessions and agrees
- **THEN** its sessions end in every account, and it leaves the list

##### Example: one project in two accounts

- **GIVEN** project `Alpha` with a running session in account A and one in account B
- **WHEN** it is removed
- **THEN** both sessions end and the list no longer has `Alpha`
