## MODIFIED Requirements

### Requirement: A project opens as the workspace

The File menu and the sidebar SHALL list the saved projects, and choosing one SHALL show its sessions and its folder in the front window. A project without sessions SHALL get one when it is chosen. Open Workspace SHALL add the folder or workspace file it opens to the list and choose it; both need an account, because the sessions belong to one. When the list cannot be saved, the folder SHALL open all the same, with a notice, and the sidebar SHALL show it for as long as it has tabs. A folder opened at launch SHALL be added too, so there is no command to add the open folder. Without an account, the sidebar SHALL list the projects, which can be put in order and removed but not opened. A folder with several paths, through links for example, SHALL be one project, with the path in the list. Picking what is open already, in the panel or in the File menu, SHALL read it again, also when it could not be read before, and picking nothing SHALL change nothing. Logos SHALL start with the projects in the sidebar, and a project opened from the menu SHALL be seen there, which then shows the projects; all windows share what the sidebar shows, and the files stay one click away. Without a project, a window SHALL offer to open a folder and SHALL NOT start `claude`, which would work in the folder of the system Logos was started in. A project SHALL be removed from the list without touching the folder itself, also when there is no account; when it has tabs in any account, the user SHALL agree first, and it leaves the list after their sessions have ended. A saved tab whose project is not in the list, as after saving only one of the two files, SHALL still be shown with its project, so that no conversation is lost.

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

#### Scenario: Picking what could not be read

- **WHEN** the user picks a workspace file again after repairing it
- **THEN** its folders are shown

##### Example: a workspace file that was repaired

- **GIVEN** a workspace file that is not JSON was picked, and then written with the folder `alpha`
- **WHEN** it is picked again
- **THEN** the folder is shown
