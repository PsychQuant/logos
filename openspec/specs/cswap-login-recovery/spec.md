# cswap-login-recovery Specification

## Purpose

Let users choose where they sign in and recover from an abandoned browser authorization without interrupting another account or session.

## Requirements

### Requirement: Explicit sign-in method

Choosing an expired account SHALL prepare a form for the selected identity. New and existing logins SHALL default to a manual link and launch only on explicit user action. The app SHALL pass --browser only when explicitly selected.

#### Scenario: Select before launching

- **WHEN** the user selects an expired account
- **THEN** the app shows the matching account without starting a login and offers a manual link by default

#### Scenario: Copy a manual link

- **WHEN** the user requests the available manual sign-in link
- **THEN** the app copies only that link, excluding adjacent text and sign-in codes, and provides a fallback if the link cannot be identified


<!-- @trace
source: fix-login-recovery
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapTerminal.swift
  - Sources/LogosBar/CswapTool.swift
  - Sources/LogosBar/CswapToolFields.swift
  - Sources/LogosBar/ManagementView.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/ToolWindowController.swift
  - Sources/LogosBar/ToolWorkspace.swift
  - Tests/LogosBarTests/CswapTerminalTests.swift
  - Tests/LogosBarTests/CswapToolTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ToolWorkspaceTests.swift
-->

---
### Requirement: Recover from an abandoned login

The panel and the management window SHALL offer cancellation for an active sign-in. Cancellation SHALL prevent a pending launch or interrupt only the owned sign-in. Controls SHALL become available after the process exits and the list has been refreshed. A retry SHALL require another explicit start and revalidate the identity.

#### Scenario: Cancel while checking the account

- **WHEN** the user cancels before the identity check finishes
- **THEN** no login or switch is launched and the controls become available after the check finishes

#### Scenario: Cancel from the panel

- **WHEN** the chosen browser is wrong and the user cancels from the quick panel
- **THEN** the active sign-in ends, the result is not success, and the user can retry manually without switching the shared account

#### Scenario: Interrupt only the login terminal

- **WHEN** the login terminal ignores typed control characters and the user cancels
- **THEN** cancellation reaches the owned foreground login process group and leaves other terminals running

#### Scenario: Cancel from management

- **WHEN** a user cancels a manual sign-in from the management window
- **THEN** the login finishes before another can start and the previous authorization content disappears

<!-- @trace
source: fix-login-recovery
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapTerminal.swift
  - Sources/LogosBar/CswapTool.swift
  - Sources/LogosBar/CswapToolFields.swift
  - Sources/LogosBar/ManagementView.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/ToolWindowController.swift
  - Sources/LogosBar/ToolWorkspace.swift
  - Tests/LogosBarTests/CswapTerminalTests.swift
  - Tests/LogosBarTests/CswapToolTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ToolWorkspaceTests.swift
-->