## Why

The fourth review of the merge of Logos Switch into Logos (PsychQuant/logos#166) found two forms of the same kind that a file picker could mix up, a request for a new login that got lost, and an icon that stayed away when the standalone app did not start.

## What Changes

- A file is filled in only in the very form that asked for it.
- A form that the user asks for while the accounts are read again opens afterwards.
- Logos takes over again when the standalone app has not started after 10 seconds.
- Nothing is removed while a copy starts of which macOS does not say where it is.
- The specs say what a rejected request means for the readings.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cswap-switcher`: the five-hour column and the standalone app
- `cswap-management`: the first login

## Impact

- Affected code: Sources/LogosBar, .github/workflows/ci.yml
