# switcher-installer Specification

## Purpose

Deliver Logos Switch in a self-contained macOS installer that preserves the previous installation until the selected build launches successfully.

## Requirements

### Requirement: Verified installer and application

The installer SHALL verify its own Developer ID signature and the embedded app against their expected identifiers, executable names and the same trusted team. It SHALL reject altered or unsigned code, missing metadata, symlinks in critical paths and mismatched versions. Verification-only mode SHALL perform no install or launch.

#### Scenario: Verify a signed pair

- **WHEN** the installer is invoked with --verify-only
- **THEN** it exits successfully only for a valid installer and corresponding payload without changing the installation

#### Scenario: Reject an untrusted copy

- **WHEN** the team, signature, bundle identity, build, or executable is wrong
- **THEN** installation stops before replacing or stopping the existing app


<!-- @trace
source: add-logos-switch-installer
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBarInstaller/Installation.swift
  - Sources/LogosBarInstaller/Installer.swift
  - Sources/LogosBarInstaller/RunningApp.swift
  - Sources/LogosBarInstaller/Verification.swift
  - Tests/LogosBarInstallerTests/InstallationTests.swift
  - Tests/LogosBarInstallerTests/RunningAppTests.swift
  - Tests/LogosBarInstallerTests/VerificationTests.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tools/build-switcher-installer.sh
-->

---
### Requirement: Safe destination and version selection

The installer SHALL install into the personal Applications directory on first use and update a single verified existing copy in place. It SHALL reject ambiguous locations, unsafe paths and downgrades. It SHALL leave preferences and account data alone.

#### Scenario: Resolve both installation locations

- **WHEN** there are zero, one or two installed copies
- **THEN** use the personal directory for zero, retain the exact existing path for one, and stop for two

#### Scenario: Refuse a downgrade or reopen the current build

- **WHEN** the current copy is newer or already matches the payload
- **THEN** a newer copy is left untouched and an identical version opens without replacement


<!-- @trace
source: add-logos-switch-installer
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBarInstaller/Installation.swift
  - Sources/LogosBarInstaller/Installer.swift
  - Sources/LogosBarInstaller/RunningApp.swift
  - Sources/LogosBarInstaller/Verification.swift
  - Tests/LogosBarInstallerTests/InstallationTests.swift
  - Tests/LogosBarInstallerTests/RunningAppTests.swift
  - Tests/LogosBarInstallerTests/VerificationTests.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tools/build-switcher-installer.sh
-->

---
### Requirement: Safe exchange and recovery

The installer SHALL verify a staged copy in the destination volume before asking the existing process to quit. It SHALL refuse to terminate an unrelated process or force termination. It SHALL check that the expected filesystem objects are still present during replacement and recovery. It SHALL retain the backup until launch succeeds and SHALL report the backup location if the original cannot be restored safely.

#### Scenario: An app cannot stop

- **WHEN** the old copy is busy, a different location is running, or a file changes before exchange
- **THEN** installation stops without overwriting the existing item

#### Scenario: Recover a failed launch

- **WHEN** starting the new version fails
- **THEN** restore the old app and restart it if previously running, or undo a first install, preserving backups if recovery is unsafe


<!-- @trace
source: add-logos-switch-installer
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBarInstaller/Installation.swift
  - Sources/LogosBarInstaller/Installer.swift
  - Sources/LogosBarInstaller/RunningApp.swift
  - Sources/LogosBarInstaller/Verification.swift
  - Tests/LogosBarInstallerTests/InstallationTests.swift
  - Tests/LogosBarInstallerTests/RunningAppTests.swift
  - Tests/LogosBarInstallerTests/VerificationTests.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tools/build-switcher-installer.sh
-->

---
### Requirement: Local release packaging

The local build SHALL provide separate installer and app archives with versioned names and SHA-256 checksums. The installer SHALL be the primary artifact. CI SHALL verify the packaged contents without publishing or installing anything.

#### Scenario: Verify artifacts without distribution

- **WHEN** building the local installer and the CI variant
- **THEN** both archives unpack with valid signatures, the nested app matches the standalone payload, and the CI variant cannot perform a real install

<!-- @trace
source: add-logos-switch-installer
updated: 2026-12-27
code:
  - .github/workflows/ci.yml
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBarInstaller/Installation.swift
  - Sources/LogosBarInstaller/Installer.swift
  - Sources/LogosBarInstaller/RunningApp.swift
  - Sources/LogosBarInstaller/Verification.swift
  - Tests/LogosBarInstallerTests/InstallationTests.swift
  - Tests/LogosBarInstallerTests/RunningAppTests.swift
  - Tests/LogosBarInstallerTests/VerificationTests.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tools/build-switcher-installer.sh
-->