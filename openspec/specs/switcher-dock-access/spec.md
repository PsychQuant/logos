# switcher-dock-access Specification

## Purpose

Provide a persistent Dock entry while Logos Switch runs so people can find their account panel or resume the existing management window.

## Requirements

### Requirement: Dock visibility

Logos Switch SHALL run as a regular macOS application with its existing icon and a single running instance. The installer SHALL remain an accessory. Closing a window SHALL leave the app available through the Dock, menu bar, and shortcut.

#### Scenario: Verify the app and installer roles

- **WHEN** the two distributions are built
- **THEN** both copies of the app include the Dock icon and regular application metadata, and the outer installer alone is an agent

#### Scenario: Foreground application

- **WHEN** Logos Switch is running with no windows open
- **THEN** it uses the regular activation policy and keeps the application menu and its existing menu bar access


<!-- @trace
source: show-switcher-in-dock
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - README.md
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/ToolWindowController.swift
  - Sources/LogosBarInstaller/Installer.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tools/build-switcher-installer.sh
-->

---
### Requirement: Reopen the current surface

A reopen request SHALL restore existing management work before showing the account panel. Reopening the panel SHALL preserve its search and avoid toggling it closed. Reopening SHALL NOT start a login, switch or duplicate a command.

#### Scenario: Reopen the panel

- **WHEN** the user reopens Logos Switch without a management window
- **THEN** the panel is shown and a second reopen preserves the visible panel and its search

#### Scenario: Resume management

- **WHEN** a management window is open or minimized, or a sign-in is active, and the user reopens Logos Switch
- **THEN** the same management window is brought forward without resetting the form or restarting the session

<!-- @trace
source: show-switcher-in-dock
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - README.md
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/ToolWindowController.swift
  - Sources/LogosBarInstaller/Installer.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tools/build-switcher-installer.sh
-->