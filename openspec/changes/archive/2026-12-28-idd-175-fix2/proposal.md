## Why

The second review of PsychQuant/logos#175 found that a file that is edited while a release is built could get into it, and a few more ways for the check to miss something.

## What Changes

- A release is built from a copy of the commit, and is put in its place in one step.
- The check looks for resources where the packages look for them, and wants each permission explained by its own text.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `app-release`: where a release is built from, and what the check looks at

## Impact

- `Tools/`, `Tests/LogosTests/ReleaseTests.swift`
