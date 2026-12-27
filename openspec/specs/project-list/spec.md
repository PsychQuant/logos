# project-list Specification

## Purpose

Defines the saved list of project folders and how a user opens one. It exists so that switching between projects does not require finding the folder again.

## Requirements

### Requirement: Project folders are kept in an ordered list

Logos SHALL save an ordered list of project folders, each with a display name, and SHALL hold each folder at most once, also after loading a file that lists one twice. Paths that lead to one folder, through links or on a volume that ignores case, are the same folder. A `..` in a path is followed from where a link leads, as the file system does. Adding projects SHALL keep the existing entries and their order and append the new ones. The user SHALL be able to change the order in the sidebar. Before a project with sessions is removed, Logos SHALL try to write the file, and SHALL end nothing when that fails; when writing fails only after they ended, the project and its tabs stay, and their conversations can be continued. When the list cannot be saved, it SHALL stay as it was and the user SHALL be told. A saved list SHALL be replaced as a whole, so that a failure halfway does not damage it. When its file is a link that the user made, the file it leads to is replaced, as for the other settings that are saved outside an import.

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

##### Example: one folder under three names

- **GIVEN** a file that lists a folder `Alpha`, a link to it, and the same folder as `ALPHA` on a volume that ignores case
- **WHEN** the list is loaded
- **THEN** only the first entry is left

#### Scenario: Path with a parent folder

- **WHEN** the path of a project has a `..` in it
- **THEN** the saved path is the folder that the file system finds

##### Example: parent of a linked folder

- **GIVEN** a folder `link` that is a link to `archive/team`
- **WHEN** projects are made from `link/../repo` and from `/work/a/../b/`
- **THEN** their paths end in `archive/repo` and are `/work/b`

#### Scenario: The list cannot be saved

- **WHEN** a project is added or removed and the file cannot be written
- **THEN** the list is unchanged and the failure is reported

##### Example: file that cannot be written

- **GIVEN** a list with `/work/alpha` whose file cannot be written
- **WHEN** `/work/beta` is added
- **THEN** adding fails and the list is `/work/alpha`

##### Example: removing a project with a session

- **GIVEN** a list with `/work/alpha`, which has a running session, whose file cannot be written
- **WHEN** `/work/alpha` is removed
- **THEN** the session keeps running, and the list is `/work/alpha`

#### Scenario: Changing the order

- **WHEN** the user moves a project in the sidebar
- **THEN** it takes the place it was moved to, and the order is saved

##### Example: the last of three first

- **GIVEN** the list `alpha`, `beta`, `gamma`
- **WHEN** `gamma` is moved to the first place, and then down by one
- **THEN** the list is `gamma`, `alpha`, `beta`, also after it is loaded again, and then `alpha`, `gamma`, `beta`


<!-- @trace
source: idd-152-fix3
updated: 2026-12-27
code:
  - README.md
-->

---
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

<!-- @trace
source: idd-152-fix6
updated: 2026-12-27
code:
  - README.md
-->