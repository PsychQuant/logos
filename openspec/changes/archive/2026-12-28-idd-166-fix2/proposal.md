## Why

The second review of the merge of Logos Switch into Logos (PsychQuant/logos#166) found that a Logos that a test started could still find and remove the standalone app of the user, that the question about a command stayed until the accounts were read again, and gaps in the handover to the standalone app.

## What Changes

- A Logos that a test started never looks for the standalone app, and accepts only a stand-in that is called `cswap`.
- The question whether to interrupt a command goes away as soon as the command has ended.
- Picking a file does not keep Logos from quitting.
- An account that needs a new login by the time of the switch is not switched to.
- The standalone app is removed only when no copy starts, and only what is still there.
- Copies of the standalone app that start are followed one by one.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cswap-switcher`: a stale selection, the ways to the panel, quitting, the standalone app, and a Logos that a test started

## Impact

- Affected code: Sources/LogosBar, Sources/Logos/App/SettingsDirectory.swift
