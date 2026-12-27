## MODIFIED Requirements

### Requirement: The last-opened workspace is restored across launches

Logos SHALL persist a single workspace locator identifying the last-opened workspace, where the locator is either a `.code-workspace` file path or a folder path. The workspace of each project SHALL be restored with its sessions; the persisted locator SHALL be used on the next launch only when no sessions are saved. When the account of the first window has no project and there is no locator, the folder Logos was started in SHALL be opened, unless it belongs to the system. No saved session SHALL start before it is clear which project the first window shows. On restore, a locator ending in the `.code-workspace` extension SHALL be read as a workspace file and any other locator SHALL be treated as an ad-hoc folder. A previously persisted plain-folder value SHALL restore as a one-root ad-hoc workspace without a separate migration step.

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

#### Scenario: Starting without a saved project

- **WHEN** Logos is started in a folder of the user, and the account of the first window has no project
- **THEN** that folder is opened; with a saved project, the project is shown instead

##### Example: the folder of the launch

| Saved projects | Started in | Shown |
| -------------- | ---------- | ----- |
| (none) | `alpha` | `alpha` |
| `beta` | `alpha` | `beta` |

#### Scenario: Starting with a folder and a saved project

- **WHEN** Logos is started with `--workspace` while another project is saved
- **THEN** that folder is shown, and the saved project starts no `claude` until it is shown

##### Example: another folder than the saved one

- **GIVEN** `alpha` is saved with one tab
- **WHEN** Logos is started with `--workspace` and `beta`
- **THEN** one `claude` starts, in `beta`, and the one in `alpha` starts when `alpha` is chosen
