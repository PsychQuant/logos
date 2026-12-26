## MODIFIED Requirements

### Requirement: Terminal appearance is saved across launches

Logos SHALL save every terminal appearance setting when it changes and SHALL restore it at the next launch. A setting that the saved file lacks, or whose saved value is outside its allowed range, SHALL take its default without affecting the other settings. Every color the terminal shows SHALL be read back: six hexadecimal digits, with or without `#` and with spaces around them, also those of a palette. A palette with a color that cannot be read, or without 16 ANSI colors, is not set. The scrollback is a whole number of lines: a number with a fraction that is typed in Settings SHALL leave it as it was.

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

##### Example: palette without number signs

- **GIVEN** a saved dark palette with background `010203` and the ANSI color ` abcdef `
- **WHEN** the settings are loaded
- **THEN** the palette is set, with `#010203` and `#abcdef` in their places

#### Scenario: Typing a number of lines

- **WHEN** a number is typed for the scrollback
- **THEN** only a whole number is taken

##### Example: whole numbers only

- **GIVEN** a scrollback of 500 lines
- **WHEN** 1.9 is typed, and then 900
- **THEN** the scrollback is 500 lines after the first and 900 after the second

### Requirement: Option key behavior is selectable

Logos SHALL offer three behaviors for the Option key: act as Meta, type special characters, and automatic. Automatic SHALL act as Meta for the layouts U.S. and ABC, as in Orca, and type special characters for all others, which use Option to compose characters. The selected input source decides: an input method is not one of these layouts, also when U.S. or ABC is the layout behind it.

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
| automatic | `com.apple.inputmethod.TCIM.Zhuyin` | no |
