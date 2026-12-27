# cswap-switcher Specification

## Purpose

Logos Switch lets a macOS user compare Claude Code accounts and deliberately choose the shared default login through cswap. It works independently of the main Logos application and Orca.

Logos Switch presents shared Claude Code accounts and comparable usage limits from cswap while keeping login changes explicit.

## Requirements

### Requirement: Independent menu bar access

Logos Switch SHALL launch as a separate menu bar application without starting Logos, a terminal, a gateway, or a sign-in flow. The status item and registered Control-Option-Command-L shortcut SHALL toggle the same keyboard-accessible panel. A shortcut registration failure SHALL leave the status item usable. The panel SHALL identify the operation as changing the shared Claude Code login and explain that independently configured sessions are outside its scope.

#### Scenario: Open without a workspace

- **WHEN** the user launches Logos Switch with Logos and Orca closed and opens the panel
- **THEN** the user can inspect accounts, request a refresh, request a recommendation and quit without opening either application

#### Scenario: Unavailable shortcut

- **WHEN** another application owns the shortcut
- **THEN** the user can still open the panel from the menu bar and see why the shortcut is unavailable


<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
### Requirement: Account list and usage comparison

On panel open and explicit refresh the switcher SHALL request cswap list --json. Only a successful schemaVersion 1 result with unique positive account numbers, complete identities and a consistent activeAccountNumber and active flags SHALL enable account actions. A null activeAccountNumber with no active rows is valid. A row identity SHALL include number, email and organizationUuid, including an empty organizationUuid for an individual account. The panel SHALL support filtering by number, email, alias or organization, distinguish matching emails across organizations and keep the shared login visible when filtered.

#### Scenario: Distinguish organizations

- **WHEN** accounts 2 and 7 have the same email and different organizations and the user searches for that email
- **THEN** both accounts remain distinguishable by number and organization
- **AND** selecting, filtering or sorting rows invokes no switch

#### Scenario: Unusable list

- **WHEN** cswap is missing, times out, exits with an error, returns an unsupported version or provides ambiguous identities or active flags
- **THEN** the panel identifies the failure, offers refresh and disables switching from any previous list

#### Scenario: Empty list

- **WHEN** a valid list contains no accounts
- **THEN** the panel explains that cswap has no accounts and offers no switch


<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
### Requirement: Weekly urgency and usage display

The panel SHALL display consumed percentages and local reset times for available fiveHour, sevenDay and scoped windows. Only valid current readings with usageStatus equal to ok SHALL be used. Missing readings SHALL appear as unknown. The panel SHALL offer original cswap order and weekly urgency order using Logos' existing weeklyRunway calculation at one common time. It SHALL rank the lowest remaining percentage points per hour first across weekly and scoped weekly windows, keep the input order for ties, and place unscored accounts last. The five-hour reading SHALL NOT affect weekly urgency.

#### Scenario: Compare known and unavailable windows

- **WHEN** the user orders the accounts by weekly urgency
- **THEN** the most constrained weekly window of each account determines its position
- **AND** a past reset ranks behind finite scores and ahead of missing scores

##### Example: Weekly urgency with ties and missing readings

| Input position | Weekly readings | Five-hour used | Score | Result position |
| --- | --- | --- | --- | --- |
| 1 | 50% used, 10 h left | 100% | 5 | 2 |
| 2 | 20% used, 10 h left and scoped 94% used, 3 h left | 10% | 2 | 1 |
| 3 | 75% used, 5 h left | 50% | 5 | 3 |
| 4 | unavailable | 0% | unknown | 5 |
| 5 | reset reached | 65% | infinity | 4 |


<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
### Requirement: Explicit recommendation preview

The switcher SHALL request a recommendation only on user action using cswap auto --once --dry-run --json. It SHALL parse version 1 JSON lines and associate a single valid dry-run switch event with a matching account number and email in the current list. A refresh or a completed switch SHALL invalidate the preview and discard any late result from the previous list. Neither the display order nor a suggestion SHALL cause an automatic switch.

#### Scenario: A suggested account differs from the first row

- **WHEN** the first row is account 2 and a successful dry-run event names account 7 with a matching email
- **THEN** the panel marks account 7 as the suggestion and keeps the current shared login unchanged

#### Scenario: No reliable recommendation

- **WHEN** the preview exits with code 2, code 3, or a malformed or unmatched result
- **THEN** the panel distinguishes no change needed, no eligible account, and unavailable recommendation respectively
- **AND** it clears the old suggestion without making the valid list unusable


<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
### Requirement: Deliberate shared login change

Only activating a named account's shared-login switch control SHALL initiate a change. The switcher SHALL re-read the list, compare the full target identity with the original selection and invoke cswap switch N --json at most once for that user action. It SHALL serialize changes across panel dismissal, reopening and repeated input. It SHALL neither launch cswap run nor alter Orca settings or restart a client.

#### Scenario: Switch by identity

- **WHEN** the user activates the switch for account 7 and a fresh list confirms the selected identity is still number 7 and inactive
- **THEN** the only mutating command is switch 7 --json
- **AND** a second click, panel dismissal or reopen during that operation cannot start another switch

#### Scenario: A stale selection cannot target another account

- **WHEN** a new list shows a different email or organization for number 7 or the number has disappeared
- **THEN** the switcher replaces the stale list and requests a new selection without switching

#### Scenario: Already active

- **WHEN** the new list confirms the selected account is already active
- **THEN** the panel reports the existing shared login and sends no switch command


<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
### Requirement: Verified switch outcome

A switch request SHALL be followed by a fresh list after the child exits. The panel SHALL announce a completed change only for a successful version 1 response with switched true, matching to.number and to.email and a matching full active identity on readback. An already-active result with matching readback SHALL be described as unchanged. The switcher SHALL distinguish a failed request from an unverified outcome, provide a way to refresh and never automatically retry or reverse a change. It SHALL NOT assert that running clients have reloaded their credentials.

#### Scenario: Confirmed change

- **WHEN** cswap returns switched true for account 7 and the next list confirms the same number, email and organization as active
- **THEN** the panel marks that account as the shared login and warns that clients can take time to notice

#### Scenario: Delayed or contradictory result

- **WHEN** a switch takes longer than 30 seconds, the response is malformed, or the next list fails or names a different identity
- **THEN** the panel withholds success and reports the pending or unverified state
- **AND** a still-running switch retains exclusive control until exit, followed by reconciliation

#### Scenario: Report a rejected change

- **WHEN** cswap rejects the change and a subsequent list confirms the previous login
- **THEN** the panel shows a failure with the confirmed previous login and does not submit another switch

<!-- @trace
source: add-cswap-switcher
updated: 2026-12-27
code:
  - LogosBar-Info.plist
  - Makefile
  - Package.swift
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapClient.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/CswapPreview.swift
  - Sources/LogosBar/LogosBarApp.swift
  - Sources/LogosBar/MenuBarController.swift
  - Sources/LogosBar/SwitchHotKey.swift
  - Sources/LogosBar/SwitcherModel.swift
  - Sources/LogosBar/SwitcherView.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogoSwitchTests/RedLineScopeTests.swift
  - Tests/LogosBarTests/CswapFixtures.swift
  - Tests/LogosBarTests/CswapListTests.swift
  - Tests/LogosBarTests/CswapPreviewTests.swift
  - Tests/LogosBarTests/CswapProcessTests.swift
  - Tests/LogosBarTests/FakeCswap.swift
  - Tests/LogosBarTests/PanelInteractionTests.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/ScriptedCswap.swift
  - Tests/LogosBarTests/SwitchOutcomeTests.swift
  - Tests/LogosBarTests/SwitcherIntegrationTests.swift
  - Tests/LogosBarTests/SwitcherModelTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
  - Tests/LogosUsageTests/RegistryUsageModelTests.swift
-->

---
### Requirement: Distinguish absent five-hour quotas from unavailable readings

The panel SHALL omit the entire five-hour column, including its label, meter and reset text, when an accepted cswap usage object has a valid weekly reading and omits the fiveHour key. The remaining meters SHALL share the available width. It SHALL preserve valid zero readings and display unknown when a reported window lacks a valid utilization. A relogin_required account SHALL show a single sign-in notice in place of its meters.

#### Scenario: Weekly-only account

- **WHEN** usage is ok with sevenDay at 44% and a scoped model at 20% but no fiveHour key
- **THEN** only the two weekly meters appear, with no replacement text for the omitted window

#### Scenario: Unknown and zero remain distinct

- **WHEN** the fiveHour field is present and pct is either null or 0
- **THEN** the field remains visible as unknown or 0% respectively

#### Scenario: Login is required

- **WHEN** account 4 has status relogin_required even if a last-known usage of 44% is available
- **THEN** the row displays 需重新登入 without stale usage bars

<!-- @trace
source: fix-switcher-quota-display
updated: 2026-12-27
code:
  - LogosBar-Info.plist
  - README.md
  - Sources/LogosBar/AccountList.swift
  - Sources/LogosBar/CswapList.swift
  - Sources/LogosBar/UsageComparison.swift
  - Tests/LogosBarTests/PanelSmokeTests.swift
  - Tests/LogosBarTests/UsageComparisonTests.swift
-->