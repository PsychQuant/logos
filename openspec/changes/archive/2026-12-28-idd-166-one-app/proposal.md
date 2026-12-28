## Why

Logos Switch was an app of its own, with an installer and versions of its own. Everyone who uses Logos installs it, so two apps only mean one more installation and one more update. PsychQuant/logos#166 makes it a part of Logos.

## What Changes

- Logos has the menu bar icon, the shortcut Control-Option-Command-L, the panel and the management window. They keep working with all windows closed.
- The panel is called 共用登入 (shared login), says that the other accounts of Logos are not affected, and names how many sessions of Logos use that login.
- Without `cswap` the panel says what it is for and how to install it.
- Quitting waits while the shared login is being changed or a command of `cswap` runs.
- While the standalone app runs, Logos leaves the icon and the shortcut to it. A button in Settings moves the standalone app to the Trash.
- **BREAKING**: the standalone app and its installer are gone from the package. The released versions stay available for download.

## Non-Goals

- Releasing Logos itself (PsychQuant/logos#175).
- Turning the accounts of `cswap` into accounts of Logos.
- Ending or restarting sessions after a switch. Claude Code takes the new login by itself.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cswap-switcher`: a part of Logos, its sessions, `cswap` that is missing, quitting, and the standalone app
- `account-credential-isolation`: the wording for one app, and the commands of the management window
- `switcher-installer`: removed
- `switcher-dock-access`: removed

## Impact

- `Sources/LogosBar`, which becomes a library, and `Sources/Logos/App`, `Models`, `Views`
- `Package.swift`, `project.yml`, `Makefile`, `.github/workflows/ci.yml`
- `README.md`, `CLAUDE.md`, `docs/design`
