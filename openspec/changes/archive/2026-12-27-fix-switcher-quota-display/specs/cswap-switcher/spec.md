## Purpose

Logos Switch presents shared Claude Code accounts and comparable usage limits from cswap while keeping login changes explicit.

## ADDED Requirements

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
