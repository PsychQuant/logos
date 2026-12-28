## Why

The seventh check of the merge of Logos Switch into Logos (PsychQuant/logos#166) found that a panel opened while the accounts are read after a command read them twice, and two behaviours that the specs left out.

## What Changes

- A reading that is running also serves a panel that is opened meanwhile, at the end of a command too.
- The specs say what a click on a link in the management window opens, and who answers for a stand-in of `cswap`.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cswap-management`: links in the interactive view
- `cswap-switcher`: the stand-in for `cswap`

## Impact

- Affected code: Sources/LogosBar
