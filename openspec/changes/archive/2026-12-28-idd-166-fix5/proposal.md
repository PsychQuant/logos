## Why

The closing review of the merge of Logos Switch into Logos (PsychQuant/logos#166) found that the specs did not name the keys of the panel, and that a form opened before the first list never got its accounts.

## What Changes

- The specs name the keys of the panel, and what an opening does while the accounts are being read.
- A form that is open before the first list gets its accounts.
- The time that the standalone app has to start does not depend on the date.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cswap-switcher`: the keys of the panel and the reading at an opening
- `cswap-management`: a form that is open before the accounts are there

## Impact

- Affected code: Sources/LogosBar, .github/workflows/ci.yml
