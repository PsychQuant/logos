## Why

The third review of the merge of Logos Switch into Logos (PsychQuant/logos#166) found rare orders of events in the removal of the standalone app and in the handover to it, a file picker that could fill in another form, and behaviour that the specs did not describe.

## What Changes

- An installed copy of the standalone app is known by its file and not only by its place.
- The apps that start are followed one by one, also when they are the same copy.
- Logos takes the shortcut when the app that had it has ended.
- A file is filled in only in the form that asked for it.
- Closing the management window asks only while a command runs.
- The specs say when the five-hour column stays unknown.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cswap-switcher`: the five-hour column, the shortcut, and the removal of the standalone app

## Impact

- Affected code: Sources/LogosBar, Sources/Logos/App, Sources/Logos/Views/Settings/SharedLoginSection.swift
