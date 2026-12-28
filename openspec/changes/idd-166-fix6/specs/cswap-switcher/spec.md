## MODIFIED Requirements

### Requirement: The shared login can be changed from anywhere

Logos SHALL offer one panel for the login that every `claude` without an account of its own shares. The menu bar icon, the shortcut Control-Option-Command-L, the Window menu, the `system` account in the account list and a button in Settings SHALL open it, also when Logos has no window open. The icon and the shortcut SHALL close it again. A setting SHALL hide the icon and leave the other ways. When the shortcut belongs to another app, the panel SHALL say so and the other ways SHALL work, and Logos SHALL take the shortcut when an app has ended and it is free. The panel SHALL be called 共用登入 and SHALL say that it changes the login of the `system` account and of tools outside Logos, and not of the other accounts of Logos. In the panel the arrow keys SHALL move between the accounts that have an action, which the one in use has only when its login has expired, and Escape and Command-W SHALL close it without ending an operation. Logos SHALL run nothing of `cswap` before the panel is opened. Each opening SHALL read the accounts, except that one while they are being read waits for that reading, and one during an operation reads them when the operation ends, if the operation has not.

#### Scenario: Opening without a workspace

- **WHEN** the user opens the panel while Logos has no window
- **THEN** the user can compare the accounts, refresh and ask for a recommendation

##### Example: nothing runs at the start

- **GIVEN** a Logos with a `cswap`
- **WHEN** it starts, opens a workspace and runs a session, and nobody opens the panel
- **THEN** `cswap` has run no command

##### Example: each opening reads the accounts once

- **GIVEN** a panel that has not been opened
- **WHEN** it is opened, and then closed and opened again with the icon and with the shortcut
- **THEN** `cswap` ran nothing before, and `list` once for each of the three

##### Example: where the panel opens

| Icon | Panel |
| ---- | ----- |
| in the menu bar | below it, inside the screen |
| none, or no room for it in the menu bar | in the middle, at the top |

##### Example: keys in the panel

- **GIVEN** an open panel with an account to switch to
- **WHEN** the user presses the down arrow, then Escape
- **THEN** the account is selected and nothing is switched, and the panel is closed

##### Example: the panel is opened while a command asks

- **GIVEN** a management window that asks whether to run a command
- **WHEN** the user opens the panel and then refuses the command
- **THEN** the accounts are read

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

##### Example: the other app ends

- **GIVEN** a Logos without the shortcut, because another app has it
- **WHEN** that app ends
- **THEN** Logos has the shortcut

#### Scenario: Settings of an earlier version

- **WHEN** Logos reads settings that were saved before this setting existed
- **THEN** the icon is shown and the other settings are kept

##### Example: a file without the setting

- **GIVEN** a `general.json` with the theme `light` and nothing about the icon
- **WHEN** Logos reads it
- **THEN** the icon is shown and the theme is `light`
