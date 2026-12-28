## Why

The review of PsychQuant/logos#175 found that the check of a download would let through apps that have become wrong later: a program for a newer macOS, a resource bundle without its contents, a signature that is right for one processor only. The package itself was right.

## What Changes

- The check looks at each processor by itself, names the resources and licences it needs, and fails when it cannot look.
- The command says what counts as packed before, never replaces a package for release, and stops when it cannot tell whether the source is as committed.
- The app for development is put together the same way.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `app-release`: what the check looks at, and when the command stops

## Impact

- `Tools/`, `Makefile`, `.github/workflows/ci.yml`, `Tests/LogosTests/ReleaseTests.swift`
