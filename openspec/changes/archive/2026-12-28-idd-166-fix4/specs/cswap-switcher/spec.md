## MODIFIED Requirements

### Requirement: Distinguish absent five-hour quotas from unavailable readings

The panel SHALL omit the entire five-hour column, including its label, meter and reset text, when an accepted cswap usage object has a valid weekly reading and omits the fiveHour key. When the usage also says that a request of the account was rejected, a missing fiveHour key does not show that there is no such quota, and the column SHALL stay. The readings that are there SHALL count as usual. The remaining meters SHALL share the available width. It SHALL preserve valid zero readings and display unknown when a reported window lacks a valid utilization. A relogin_required account SHALL show a single sign-in notice in place of its meters.

#### Scenario: Weekly-only account

- **WHEN** usage is ok with sevenDay at 44% and a scoped model at 20% but no fiveHour key
- **THEN** only the two weekly meters appear, with no replacement text for the omitted window

#### Scenario: Unknown and zero remain distinct

- **WHEN** the fiveHour field is present and pct is either null or 0
- **THEN** the field remains visible as unknown or 0% respectively

#### Scenario: Login is required

- **WHEN** account 4 has status relogin_required even if a last-known usage of 44% is available
- **THEN** the row displays 需重新登入 without stale usage bars

#### Scenario: The usage could not be read

- **WHEN** an account has no five-hour reading, and its weekly one is missing or the usage says that a request was rejected
- **THEN** the five-hour column stays and says that the reading is unknown

##### Example: what stays unknown

| Status | Usage |
| ------ | ----- |
| `ok` | `{}` |
| `ok` | `{"sevenDay":{"pct":null}}` |
| `ok` | `{"sevenDay":{"pct":44},"rejected":{"retryAfterS":60}}` |
| `unavailable` | `{"sevenDay":{"pct":44}}` |

### Requirement: Logos makes way for the standalone app

While the standalone app Logos Switch starts or runs, Logos SHALL show no menu bar icon and SHALL NOT hold the shortcut, whichever of the two started first. The panel SHALL say so. When the standalone app has begun to start before Logos did, Logos SHALL make way as soon as macOS reports that it has started. When every copy of the standalone app has ended, or has not started 10 seconds after it began to, Logos SHALL take over both without a relaunch.

#### Scenario: The standalone app starts and ends

- **WHEN** the standalone app starts while Logos runs, and later ends
- **THEN** Logos gives up its icon and shortcut, and takes them back

##### Example: one after the other

- **GIVEN** Logos with an icon and the shortcut
- **WHEN** the standalone app starts, and then ends
- **THEN** there is no icon of Logos while it runs, and one again afterwards

##### Example: Settings opened while it starts

- **GIVEN** a standalone app that has begun to start and is not among the running apps yet
- **WHEN** the user opens Settings, which looks for it again
- **THEN** Logos still has no icon and no shortcut, and takes them back when the app has not started after 10 seconds

##### Example: another copy ends while it starts

- **GIVEN** two copies of the standalone app, of which one has begun to start
- **WHEN** the other one ends
- **THEN** Logos still has no icon and no shortcut

##### Example: Logos starts while it does

- **GIVEN** a Logos that has started after the standalone app had begun to
- **WHEN** the standalone app has started
- **THEN** Logos gives up its icon and shortcut

##### Example: it does not start after all

- **GIVEN** a standalone app that has begun to start
- **WHEN** nothing more is heard of it for 10 seconds
- **THEN** Logos has its icon and the shortcut again

### Requirement: The standalone app can be removed

When the standalone app is in one of the two Applications folders, Settings SHALL offer to move it to the Trash, name where it is, and ask first. Logos SHALL ask the running app to quit and SHALL NOT force it. When it does not quit, or one of the copies starts or runs again at the moment they would be moved, nothing SHALL be moved and Settings SHALL say why. The same holds when a copy starts and macOS does not say which one. Only the copies that the user agreed to and that are still there SHALL be moved, all at once. Whatever has been put in the place of one of them, a newer version included, is not such a copy. Apps with another identifier and copies in other places SHALL NOT be touched.

#### Scenario: Removing the standalone app

- **WHEN** the user agrees to move the standalone app to the Trash
- **THEN** it quits and is in the Trash, and Settings no longer offers it

##### Example: what is offered

| Found | Offered |
| ----- | ------- |
| in the Applications folder of the user | yes |
| in `/Applications` | yes |
| in another folder, such as a build | no |
| none | no |

#### Scenario: The standalone app does not quit

- **WHEN** the standalone app refuses to quit, for example during a login
- **THEN** it stays where it is and Settings says that it is busy

##### Example: a busy app

- **GIVEN** an app that is still running after it was asked to quit
- **WHEN** the time allowed is over
- **THEN** nothing was moved and the result is that it is busy

#### Scenario: Something changes while the app quits

- **WHEN** the standalone app is started again, or another copy appears, while Logos waits for it to quit
- **THEN** Logos moves nothing that runs, and nothing that the user was not asked about

##### Example: changes during the wait

| Meanwhile | Moved | Result |
| --------- | ----- | ------ |
| the same copy was started again | nothing | busy |
| one of two copies has begun to start again | nothing | busy |
| something else has taken its place | nothing | moved |
| a copy in the other Applications folder appeared | the copy that was agreed to | moved |
