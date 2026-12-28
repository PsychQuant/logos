## Why

The first review of the merge of Logos Switch into Logos (PsychQuant/logos#166) found behaviour that the specs did not describe, a command that kept Logos from quitting for longer than needed, and a removal of the standalone app that did not look again after waiting.

## What Changes

- The specs describe the choices that leave the account to `cswap`, the button in Settings, and a Logos that a test started.
- Only a command that the user has agreed to and that has not ended keeps Logos from quitting.
- A new login always opens the login form.
- Only the copies of the standalone app that the user agreed to are moved, and only when they do not run.
- Logos does not take the icon and the shortcut back while the standalone app starts.
- A completed switch is confirmed whatever reason the response gives.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cswap-switcher`: quitting, the standalone app, the outcome of a switch, the ways to the panel, and a Logos that a test started
- `cswap-management`: the first login and keys among arguments

## Impact

- Affected code: Sources/LogosBar, Sources/Logos/App/LogosAppDelegate.swift, Sources/Logos/Views/Settings/SharedLoginSection.swift, Makefile, .github/workflows/ci.yml
