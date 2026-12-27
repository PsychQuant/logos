# switcher-usage-limits Specification

## Purpose

Expose cswap auto-switch thresholds and contextual account commands without changing a user's login or silently enabling rotation.

## Requirements

### Requirement: Effective thresholds

The app SHALL read configured thresholds from cswap and distinguish an inherited value, an override and an unknown value. A separate weekly setting SHALL take precedence over the effective account threshold for weekly windows. Weekly-only accounts SHALL omit the five-hour line.

#### Scenario: Resolve the active limits

- **WHEN** the global threshold is 90 and account 7 overrides it with 80
- **THEN** the account uses 80 for both windows until the weekly setting is set to 95, after which its weekly line is 95 and its five-hour line stays at 80

#### Scenario: Handle missing or malformed data

- **WHEN** the settings cannot be validated or an individual override is malformed
- **THEN** affected values are unavailable and the app keeps other account actions usable


<!-- @trace
source: add-usage-limit-controls
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapTool.swift
  - Sources/LogosBar/CswapToolFields.swift
  - Sources/LogosBar/ManagementView.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/ToolWorkspace.swift
  - Sources/LogosBar/UsageLimits.swift
  - Sources/LogosBar/UsageLimitsView.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/LimitChangeTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ToolWorkspaceTests.swift
  - Tests/LogosBarTests/UsageLimitTests.swift
-->

---
### Requirement: Save one threshold

The app SHALL validate, confirm, and apply a single setting or reset using fixed cswap arguments. For a targeted account it SHALL verify the original number, email and organization before writing. It SHALL read back the result, avoid automatic retries and prevent overlapping changes.

#### Scenario: Save and reset

- **WHEN** the user confirms setting or restoring a common, weekly or account threshold
- **THEN** exactly one matching update runs and success requires a consistent readback

#### Scenario: Reject unsafe changes

- **WHEN** input is invalid, the user cancels, another task is running or the target has changed
- **THEN** no threshold update or account switch runs


<!-- @trace
source: add-usage-limit-controls
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapTool.swift
  - Sources/LogosBar/CswapToolFields.swift
  - Sources/LogosBar/ManagementView.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/ToolWorkspace.swift
  - Sources/LogosBar/UsageLimits.swift
  - Sources/LogosBar/UsageLimitsView.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/LimitChangeTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ToolWorkspaceTests.swift
  - Tests/LogosBarTests/UsageLimitTests.swift
-->

---
### Requirement: Contextual account controls

The panel SHALL offer a limits entry point and contextual shortcuts to account operations. Choosing an action SHALL open a preselected editable view without executing the command or disrupting an active login.

#### Scenario: Open from an account

- **WHEN** a user chooses a limit, alias, rotation policy, login or session command from account 7
- **THEN** the respective interface opens for that verified identity without starting an operation

#### Scenario: Discover and use the limit editor

- **WHEN** the user opens limits from the panel or the management sidebar
- **THEN** the user can see and edit the common, weekly and account values, including the source of an inherited threshold

<!-- @trace
source: add-usage-limit-controls
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapTool.swift
  - Sources/LogosBar/CswapToolFields.swift
  - Sources/LogosBar/ManagementView.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/ToolWorkspace.swift
  - Sources/LogosBar/UsageLimits.swift
  - Sources/LogosBar/UsageLimitsView.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/LimitChangeTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ToolWorkspaceTests.swift
  - Tests/LogosBarTests/UsageLimitTests.swift
-->