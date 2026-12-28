## REMOVED Requirements

### Requirement: Independent menu bar access

**Reason**: The switcher is a part of Logos and no longer an app of its own.
**Migration**: See "The shared login can be changed from anywhere".

## ADDED Requirements

### Requirement: The shared login can be changed from anywhere

Logos SHALL offer one panel for the login that every `claude` without an account of its own shares. The menu bar icon, the shortcut Control-Option-Command-L, the Window menu and the `system` account in the account list SHALL open it, also when Logos has no window open. The icon and the shortcut SHALL close it again. A setting SHALL hide the icon and leave the other ways. When the shortcut belongs to another app, the panel SHALL say so and the other ways SHALL work. The panel SHALL be called 共用登入 and SHALL say that it changes the login of the `system` account and of tools outside Logos, and not of the other accounts of Logos. Logos SHALL run nothing of `cswap` before the panel is opened.

#### Scenario: Opening without a workspace

- **WHEN** the user opens the panel while Logos has no window
- **THEN** the user can compare the accounts, refresh and ask for a recommendation

##### Example: nothing runs before the panel opens

- **GIVEN** a Logos that has just started
- **WHEN** nothing is opened, and then the panel is
- **THEN** `cswap` ran no command before, and `list` once after

##### Example: where the panel opens

| Icon | Panel |
| ---- | ----- |
| in the menu bar | below it, inside the screen |
| none, or no room for it in the menu bar | in the middle, at the top |

#### Scenario: Hiding the icon

- **WHEN** the user hides the icon in Settings
- **THEN** the icon is gone at once and after a relaunch, and the shortcut still opens the panel

##### Example: icon and shortcut

| Setting | Standalone app runs | Icon | Shortcut |
| ------- | ------------------- | ---- | -------- |
| shown | no | yes | yes |
| hidden | no | no | yes |
| shown | yes | no | no |
| hidden | yes | no | no |

#### Scenario: Unavailable shortcut

- **WHEN** another application owns the shortcut
- **THEN** the panel opens in the other ways and says that the shortcut is unavailable

##### Example: another app has the shortcut

- **GIVEN** a shortcut that cannot be registered
- **WHEN** the panel is opened from the icon
- **THEN** it shows the accounts and the notice about the shortcut

#### Scenario: Settings of an earlier version

- **WHEN** Logos reads settings that were saved before this setting existed
- **THEN** the icon is shown and the other settings are kept

##### Example: a file without the setting

- **GIVEN** a `general.json` with the theme `light` and nothing about the icon
- **WHEN** Logos reads it
- **THEN** the icon is shown and the theme is `light`

### Requirement: The panel names the sessions that share the login

While sessions of the `system` account run in Logos, the panel SHALL say how many, that Claude Code takes the new login by itself in about half a minute, and that it can ask first. A change of the shared login SHALL NOT end or restart a session, and SHALL NOT change the account of a window.

#### Scenario: Sessions of several accounts

- **WHEN** the panel is open while sessions run
- **THEN** it counts those of the `system` account only

##### Example: two of three

- **GIVEN** two running sessions of the `system` account and one of another account
- **WHEN** the panel asks for the number
- **THEN** it is 2, and 1 after one of the two has ended

### Requirement: Logos works without cswap

Logos SHALL start and work without `cswap`. The panel SHALL then say what `cswap` is for, show the command that installs it with a way to copy it, and link to its page. After the installation, refreshing SHALL be enough.

#### Scenario: cswap is missing

- **WHEN** the panel is opened and there is no `cswap`
- **THEN** it explains how to install it and offers no switch

##### Example: installed while the panel is open

- **GIVEN** a panel that found no `cswap`
- **WHEN** `cswap` is installed and the user refreshes
- **THEN** the panel shows the accounts

### Requirement: Quitting does not interrupt a change of the login

While the shared login is being changed, or a command of the management window runs, Logos SHALL NOT quit, SHALL NOT end any session, and SHALL show what it waits for. It SHALL quit as usual otherwise.

#### Scenario: Quitting during an operation

- **WHEN** the user quits Logos while an operation on the shared login is in progress
- **THEN** Logos stays open with its sessions and shows the operation

##### Example: what holds quitting back

| State | Quits | Shows |
| ----- | ----- | ----- |
| nothing in progress | yes | nothing |
| checking or switching the login | no | the panel |
| a command of the management window runs | no | the management window |

#### Scenario: The operation ends while its question is shown

- **WHEN** the operation ends before the user has answered the question in the management window
- **THEN** the question goes away, because it would keep Logos from quitting

##### Example: a command that has ended meanwhile

- **GIVEN** a running command and the question that appeared on quitting
- **WHEN** the command ends
- **THEN** the question is gone, the result is shown, and quitting is possible

### Requirement: Logos makes way for the standalone app

While the standalone app Logos Switch runs, Logos SHALL show no menu bar icon and SHALL NOT hold the shortcut, whichever of the two started first. The panel SHALL say so. When the standalone app has ended, Logos SHALL take over both without a relaunch.

#### Scenario: The standalone app starts and ends

- **WHEN** the standalone app starts while Logos runs, and later ends
- **THEN** Logos gives up its icon and shortcut, and takes them back

##### Example: one after the other

- **GIVEN** Logos with an icon and the shortcut
- **WHEN** the standalone app starts, and then ends
- **THEN** there is no icon of Logos while it runs, and one again afterwards

### Requirement: The standalone app can be removed

When the standalone app is in one of the two Applications folders, Settings SHALL offer to move it to the Trash, name where it is, and ask first. Logos SHALL ask the running app to quit and SHALL NOT force it. When it does not quit, nothing SHALL be moved and Settings SHALL say why. Apps with another identifier and copies in other places SHALL NOT be touched.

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
