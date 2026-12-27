## MODIFIED Requirements

### Requirement: The session working directory is the workspace's first folder

A new `claude` session's working directory SHALL be the first folder of its project's workspace, or the folder of the workspace file when that cannot be read. The rule SHALL be deterministic and SHALL NOT depend on the active file, selection, or session order. A session SHALL keep that folder from then on, also after a relaunch, and a pane made by a split SHALL work in the folder of the pane it was split from.

#### Scenario: First folder is the session cwd

- **WHEN** a session is spawned for a multi-folder workspace
- **THEN** its working directory is the workspace's first folder

##### Example: cwd for the resolved multi-root workspace

- **GIVEN** the resolved root folders `/repos/myproj/app` then `/repos/shared-lib`
- **WHEN** a `claude` session is spawned for that workspace
- **THEN** the session working directory is `/repos/myproj/app`
