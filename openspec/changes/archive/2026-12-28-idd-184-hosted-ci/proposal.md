## Why

With Xcode 26, which the Macs of GitHub have, a build leaves a list of files with folders of that Mac among the resources of the terminal, so that no download can be made there (PsychQuant/logos#184).

## What Changes

- What a build leaves beside the resources is not put into the app.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `app-release`: what does not belong to the app

## Impact

- `Tools/assemble-app.sh`, `.github/workflows/ci.yml`, `Tests/LogosTests/ReleaseTests.swift`, `Tests/LogosBarTests/CswapProcessTests.swift`
