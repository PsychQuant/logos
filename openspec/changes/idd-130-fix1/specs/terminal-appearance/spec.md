## MODIFIED Requirements

### Requirement: Terminal appearance is saved across launches

Logos SHALL save every terminal appearance setting when it changes and SHALL restore it at the next launch. A setting that the saved file lacks, or whose saved value is outside its allowed range, SHALL take its default without affecting the other settings. Every color the terminal shows SHALL be read back: six hexadecimal digits, with or without `#` and with spaces around them.

#### Scenario: Appearance survives a relaunch

- **WHEN** terminal settings are changed and the app is launched again
- **THEN** the terminal settings hold the changed values

##### Example: changed settings are read back

- **GIVEN** a terminal font size of 15, line height of 1.2, cursor shape `bar`, and scrollback of 5000 lines
- **WHEN** the settings are loaded again from the same folder
- **THEN** the font size is 15, the line height is 1.2, the cursor shape is `bar`, and the scrollback is 5000 lines

#### Scenario: Incomplete or damaged values fall back one at a time

- **WHEN** the saved file lacks a setting or holds a value outside its range
- **THEN** that setting takes its default and the remaining settings keep their saved values

##### Example: one missing and one out-of-range value

- **GIVEN** a saved file with font name `Monaco`, font size 9999, and no line height
- **WHEN** the settings are loaded
- **THEN** the font name is `Monaco`, the font size is 13, and the line height is 1

##### Example: colors without the number sign

- **GIVEN** a saved file with background ` abcdef ` and foreground `#12`
- **WHEN** the settings are loaded
- **THEN** the background is `#abcdef` and the foreground is `#d4d4d4`

### Requirement: Option key behavior is selectable

Logos SHALL offer three behaviors for the Option key: act as Meta, type special characters, and automatic. Automatic SHALL act as Meta for the layouts U.S. and ABC, as in Orca, and type special characters for all others, which use Option to compose characters.

#### Scenario: Automatic Option key

- **WHEN** the Option key setting is automatic
- **THEN** the keyboard layout decides whether Option acts as Meta

##### Example: Option key by layout

| Setting | Keyboard layout | Option acts as Meta |
| ------- | --------------- | ------------------- |
| meta | `com.apple.keylayout.German` | yes |
| characters | `com.apple.keylayout.US` | no |
| automatic | `com.apple.keylayout.US` | yes |
| automatic | `com.apple.keylayout.ABC` | yes |
| automatic | `com.apple.keylayout.USInternational-PC` | no |
| automatic | `com.apple.keylayout.German` | no |

## ADDED Requirements

### Requirement: The app theme takes effect at once

When the app theme changes, in Settings or through an import, Logos SHALL show open windows in the new theme without a relaunch.

#### Scenario: Changing the theme

- **WHEN** the theme setting changes
- **THEN** views that read the theme are told about the change

##### Example: from dark to light

- **GIVEN** the theme `dark` and an observer that has read it
- **WHEN** the theme is set to `light`
- **THEN** the observer is notified
