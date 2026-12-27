## MODIFIED Requirements

### Requirement: The session working directory is the workspace's first folder

A new `claude` session's working directory SHALL be the first folder of its project's workspace. The rule SHALL be deterministic and SHALL NOT depend on the active file, selection, or session order. A session SHALL keep that folder from then on, also after a relaunch, and a pane made by a split SHALL work in the folder of the pane it was split from.

#### Scenario: First folder is the session cwd

- **WHEN** a session is spawned for a multi-folder workspace
- **THEN** its working directory is the workspace's first folder

##### Example: cwd for the resolved multi-root workspace

- **GIVEN** the resolved root folders `/repos/myproj/app` then `/repos/shared-lib`
- **WHEN** a `claude` session is spawned for that workspace
- **THEN** the session working directory is `/repos/myproj/app`

### Requirement: The last-opened workspace is restored across launches

Logos SHALL persist a single workspace locator identifying the last-opened workspace, where the locator is either a `.code-workspace` file path or a folder path. The workspace of each project SHALL be restored with its sessions; the persisted locator SHALL be used on the next launch only when no sessions are saved. On restore, a locator ending in the `.code-workspace` extension SHALL be read as a workspace file and any other locator SHALL be treated as an ad-hoc folder. A previously persisted plain-folder value SHALL restore as a one-root ad-hoc workspace without a separate migration step.

#### Scenario: Workspace-file locator restores

- **WHEN** the last-opened workspace was a `.code-workspace` file and Logos relaunches
- **THEN** that file is read and its multi-root workspace is restored

#### Scenario: Legacy folder value restores as ad-hoc

- **WHEN** the persisted locator is a plain folder path saved before this capability existed
- **THEN** it restores as a one-root ad-hoc workspace

#### Scenario: Sessions are saved

- **WHEN** sessions are saved for the account of the window
- **THEN** the window shows the project that was active, not the persisted locator

##### Example: a project and another locator

- **GIVEN** saved sessions with the active project `/work/beta`, and `/work/alpha` as the persisted locator
- **WHEN** Logos starts
- **THEN** the window shows `/work/beta`, and no project was added for `/work/alpha`

## ADDED Requirements

### Requirement: Every project has its own file tree

Each project of an account SHALL have its own file tree, open files and preview, and SHALL keep them while another project is shown.

#### Scenario: Moving between projects

- **WHEN** a user moves to another project and back
- **THEN** the files that were open in the first are open again

##### Example: one open file each

- **GIVEN** project `Alpha` with `a.swift` open and project `Beta` with `b.swift` open
- **WHEN** the user moves from `Alpha` to `Beta` and back
- **THEN** the open files are `a.swift`, then `b.swift`, then `a.swift`
