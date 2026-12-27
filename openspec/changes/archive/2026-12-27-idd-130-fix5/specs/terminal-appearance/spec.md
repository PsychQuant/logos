## MODIFIED Requirements

### Requirement: Terminal appearance is saved across launches

Logos SHALL save every terminal appearance setting when it changes and SHALL restore it at the next launch. The saved file SHALL be replaced as a whole, so that a failure halfway does not damage it. A setting that the saved file lacks, or whose saved value is outside its allowed range, SHALL take its default without affecting the other settings. Every color the terminal shows SHALL be read back: six hexadecimal digits, with or without `#` and with spaces around them, also those of a palette. A palette with a color that cannot be read, or without 16 ANSI colors, is not set. The scrollback is a whole number of lines: a number with a fraction that is typed in Settings SHALL leave it as it was, also outside the allowed range, while a whole number outside the range becomes the nearest allowed one.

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
- **WHEN** 1.9, -0.5 and 1000000.5 are typed, and then 900 and 2000000
- **THEN** the scrollback is 500 lines after each of the first three, then 900, and then 1000000
