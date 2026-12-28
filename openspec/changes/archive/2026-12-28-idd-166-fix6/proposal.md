## Why

The check of the last fixes of the merge of Logos Switch into Logos (PsychQuant/logos#166) found an opening of the panel after which the accounts were not read, and a sentence about the arrow keys that left out which accounts they stop at.

## What Changes

- An opening of the panel during an operation reads the accounts when that ends without having done so.
- The spec says between which accounts the arrow keys move.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cswap-switcher`: the reading at an opening, and the arrow keys

## Impact

- Affected code: Sources/LogosBar, .github/workflows/ci.yml
