## MODIFIED Requirements

### Requirement: A headless smoke test asserts the critical lifecycle flow

The project SHALL provide a headless smoke test that launches the real bundled application against a temporary workspace and asserts the critical-flow lifecycle sequence (launch, workspace load, claude spawn, process exit, restart) by reading the unified-log trail. The smoke test SHALL NOT require valid claude credentials: it asserts that the spawn and exit lifecycle records appear, and tolerates claude's own authentication failure. The smoke test SHALL be runnable without launching from the default unit-test run. It SHALL launch Logos with a settings folder of its own, so that it neither restores nor changes the sessions of the user.

#### Scenario: Smoke passes without credentials

- **WHEN** the smoke test launches the bundled app with no authenticated account
- **THEN** the test observes the spawn and exit `.notice` records within its timeout and passes, regardless of whether claude authenticated

#### Scenario: Missing lifecycle event fails the smoke test

- **WHEN** an expected lifecycle `.notice` (for example, the spawn record) is absent within the timeout
- **THEN** the smoke test fails and reports the lifecycle records it actually observed

#### Scenario: A settings folder at launch

- **WHEN** Logos is launched with `--settings-directory` and a folder
- **THEN** every settings file is read from and written to that folder

##### Example: the argument decides the folder

| Launch arguments | Settings folder |
| ---------------- | --------------- |
| (none) | the one of the user |
| `--settings-directory`, `/tmp/x` | `/tmp/x` |
| `--settings-directory` without a folder | the one of the user |
| `--settings-directory`, `relative` | the one of the user |
