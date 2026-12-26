## MODIFIED Requirements

### Requirement: Reading leaves Orca untouched

Logos SHALL open the Orca database read-only and SHALL NOT change, create or remove a database, write-ahead log or settings file of Orca. The shared-memory index that SQLite keeps beside a write-ahead log holds locks and no settings, and is exempt. Reading SHALL NOT keep Orca from writing: beside a write-ahead log only the shared read lock of SQLite is taken, and without one no lock at all. Reading SHALL work while Orca is running, SHALL include changes that are still in the write-ahead log, and SHALL NOT accept a result when the database file changed during an unlocked read. When the database is a symbolic link, the file it leads to and the log beside that file are the ones that count.

#### Scenario: Reading a database at rest

- **WHEN** the database has no write-ahead log beside it
- **THEN** the values are read and the folder is unchanged

##### Example: folder is byte-identical afterwards

- **GIVEN** a profile database in write-ahead-log mode with no log file beside it
- **WHEN** the settings are read
- **THEN** the folder holds the same files with the same contents and modification times

#### Scenario: Reading while a writer is connected

- **WHEN** another process holds the database open with changes in its write-ahead log
- **THEN** the values include those changes

##### Example: value that is only in the log

- **GIVEN** a writer that changed the font size from 12 to 17 and has not checkpointed
- **WHEN** the settings are read
- **THEN** the font size is 17

#### Scenario: Database that keeps changing

- **WHEN** the database file changes during each of three unlocked reads
- **THEN** the import stops and asks the user to try again

##### Example: three changed reads in a row

- **GIVEN** a database file whose modification time differs before and after every read
- **WHEN** the settings are read
- **THEN** exactly three reads are made and the changed-while-reading error is reported

#### Scenario: Orca writes during a read

- **WHEN** Orca saves a setting while an import is reading
- **THEN** Orca's change is saved at once and the import keeps the state it started with

##### Example: a write in the middle of a read

- **GIVEN** a writer connected to the database with font size 12 in its write-ahead log
- **WHEN** the writer changes the font size to 17 between two queries of one read
- **THEN** the change of the writer succeeds and both queries return 12

### Requirement: Secrets are not read

Logos SHALL ask the database only for the values it can import, by name, and only when they have the type of that setting, so that no other value leaves the query. Of an object or a list it SHALL take only the entries it uses, of a project it imports only the path and the name, and of any other project only that it is remote or hidden. Of the bold weight, which it can only report, it SHALL take only that it is set. The settings file is one text and is parsed as a whole; of its values Logos SHALL keep only those it can import and that are allowed. Logos SHALL NOT show, log or save the value of any other Orca setting. Settings that are not imported SHALL be reported by name and reason only. A setting whose name contains `cookie`, `token`, `secret`, `password`, `credential`, `apikey` or `defaultenv`, in any case, SHALL be reported as one that can hold secrets, and not as a missing feature. The arguments for `claude` are imported as the user wrote them and are shown in full in the preview, where they can be turned off. Logos SHALL NOT claim to recognize a secret that the user typed into them as plain text.

#### Scenario: Secrets beside ordinary settings

- **WHEN** the Orca settings hold cookies, tokens and environment variables next to terminal settings
- **THEN** no output of the import contains their values

##### Example: marker strings stay out

- **GIVEN** Orca settings with a session cookie, an agent environment variable and a command for another agent, each holding a marker string
- **WHEN** the settings are read and the result, the report of settings not imported and every error text are written out
- **THEN** the marker strings appear in none of them, and the session cookie and the agent environment variables are reported as able to hold secrets

##### Example: values of another type

- **GIVEN** a marker string inside an object stored as the font size, as text stored as the line height, inside an override that is not a color, in a custom theme, in a list stored as the commands, in the connection of a project, in the path and the name of a hidden project, and in the settings file as an object stored as the font size; and a bold weight of 712
- **WHEN** the settings are read
- **THEN** neither what was read from the database nor what was kept of the file contains the marker, what was read from the database does not contain 712, and each of these except the custom theme is reported as not imported

### Requirement: An unknown database format stops the import

Logos SHALL import nothing when the database version is not one it knows or when an expected table or document is missing, malformed or present more than once, and SHALL say so. The document of the projects is the exception: Orca stores each document when it first saves it, so a profile that never had a project can lack this one, and then there are no projects to import.

#### Scenario: Format differs from the known one

- **WHEN** the database does not have the known version and structure
- **THEN** the import stops with an error that names the difference

##### Example: refused databases

| Database | Error |
| -------- | ----- |
| version 4 | unsupported version 4 |
| version 3 without the documents table | unexpected structure |
| version 3 whose settings document is a list | unexpected structure |
| version 3 with two settings documents | unexpected structure |
| version 3 with a projects document that has no value | unexpected structure |
| a text file | not a database |

#### Scenario: Orca without projects

- **WHEN** the database has a settings document and no projects document
- **THEN** the settings are imported

##### Example: no projects document

- **GIVEN** a version 3 database with font size 15 and no projects document
- **WHEN** the settings are read
- **THEN** the font size is 15, there are no projects, and nothing is reported as not imported

### Requirement: Palettes are resolved to colors

Logos SHALL turn the selected Orca theme of each slot into colors, from the built-in themes or the user's custom themes, with the color overrides of that slot on top. A theme that cannot be resolved SHALL be reported as not imported, and so SHALL the number of overrides that are not colors, which are left out. Overrides that are colors but have no theme to go on top of SHALL be reported as not imported. A slot whose theme name is empty has no palette, which is different from a slot that is not set. Older Orca versions had one set of overrides for both slots: as in Orca, the dark overrides SHALL also apply to the light slot when it has none of its own, the overrides are not marked as split, the app theme is not `dark` and a separate light theme is not turned off.

#### Scenario: Resolving a theme

- **WHEN** a slot names a theme and has color overrides
- **THEN** the imported palette holds the theme colors with the overrides applied

##### Example: built-in, custom and unknown themes

| Dark theme | Override | Background | Reported |
| ---------- | -------- | ---------- | -------- |
| `Ghostty Default Style Dark` | (none) | `#282c34` | no |
| `Ghostty Default Style Dark` | background ` ABC ` | `#aabbcc` | no |
| `custom:manual:mine` with background `#010203` | (none) | `#010203` | no |
| `plugin:some-plugin/night` | (none) | (no palette) | yes |
| `No Such Theme` | (none) | (no palette) | yes |
| `Ghostty Default Style Dark` | background `sky` | `#282c34` | yes |
| (empty) | (none) | (no palette) | no |

#### Scenario: Overrides from before the slots had their own

- **WHEN** a profile has only the older set of overrides
- **THEN** both slots use it

##### Example: one set for both slots

- **GIVEN** the app theme `system`, a theme for each slot, the dark override cursor `#111111`, no light overrides and no mark that they are split
- **WHEN** the settings are read
- **THEN** the cursor is `#111111` in both palettes

#### Scenario: Colors without a theme

- **WHEN** color overrides have no imported theme in their slot
- **THEN** they are reported as not imported

##### Example: overrides that nothing can carry

| Dark theme | Dark overrides | Light theme | Light overrides | Reported |
| ---------- | -------------- | ----------- | --------------- | -------- |
| (empty) | red | (not set) | (not set) | `terminalColorOverrides` |
| (not set) | (not set) | (not set) | red | `terminalColorOverridesLight` |
| (not set) | red | `Builtin Tango Light` | (not set) | (nothing, the light slot uses them) |

### Requirement: The claude command is imported without a shell

Logos SHALL split the `claude` command and default arguments of Orca into a program and arguments without running a shell, with the words a shell would make of them. It SHALL expand only `~` alone or before `/` at the start of a word. It SHALL refuse a text whose meaning depends on a shell, a command that begins with an environment variable, also when that word is quoted, a command whose program starts another one, options that name one session or run `claude` without a terminal (`--session-id`, `--resume`, `-r`, `--continue`, `-c`, `--print`, `-p`), a `--` that ends the options, because Logos adds options of its own after them, and settings written inline as JSON, that is, an argument or its value after `=` that starts with `{` or `[`, because they can hold secrets. The programs that start another one are the shells `sh`, `bash`, `zsh`, `dash`, `ksh`, `csh`, `tcsh` and `fish`, and `env`, `nice`, `nohup`, `time`, `timeout`, `caffeinate`, `arch`, `sudo`, `doas`, `xargs`, `exec`, `command`, `eval`, `noglob` and `nocorrect`. Their names count in any case, and also when the program is a link that leads to one of them. This list cannot be complete, so a program whose name does not begin with `claude` SHALL also be refused when one of its arguments assigns a variable (`NAME=value`) or names a program of the list. A line break inside quotes is part of an argument. A refused text SHALL be reported as not imported.

#### Scenario: Splitting a command

- **WHEN** Orca holds a command for `claude`
- **THEN** the program and the arguments are imported, or the command is reported as not imported

##### Example: accepted and refused commands

| Command | Program | Arguments |
| ------- | ------- | --------- |
| `/opt/tools/claude --model opus` | `/opt/tools/claude` | `--model`, `opus` |
| `"/opt/my tools/claude" --name 'a b'` | `/opt/my tools/claude` | `--name`, `a b` |
| `claude --model $MODEL` | (refused) | |
| `FOO=1 claude` | (refused) | |
| `env FOO=1 claude` | (refused) | |
| `claude; rm x` | (refused) | |
| `claude "unclosed` | (refused) | |
| `claude --session-id 1` | (refused) | |
| `~/bin/claude` | `bin/claude` in the home folder | |
| `/opt/claude --add-dir '/a (b)'` | `/opt/claude` | `--add-dir`, `/a (b)` |
| `claude --name 'costs $5' 'a=b'` | `claude` | `--name`, `costs $5`, `a=b` |
| `claude --name ""` | `claude` | `--name`, (an empty argument) |
| `claude --name "a\qb"` | `claude` | `--name`, `a\qb` |
| `/opt/my-agent --fast` | `/opt/my-agent` | `--fast` |
| `/opt/my-agent A=1 claude` | (refused) | |
| `setsid env FOO=1 claude` | (refused) | |
| `/usr/bin/ENV FOO=1 claude` | (refused) | |
| `'FOO=1' claude` | (refused) | |
| `claude -- -report` | (refused) | |
| `/usr/bin/env -S 'FOO=1 claude'` | (refused) | |
| `/bin/zsh -l claude` | (refused) | |
| `claude --print` | (refused) | |
| `claude --settings '{"env":{}}'` | (refused) | |
| `claude --settings=' {"env":{}}'` | (refused) | |
| `claude --mcp-config '[{"a":1}]'` | (refused) | |

##### Example: the words are those of a shell

- **GIVEN** 400 random texts made of letters, `=`, `~`, `/`, `-`, spaces, tabs, no-break spaces, line breaks, quotes and backslashes, from a fixed seed
- **WHEN** each is read as the default arguments of Orca
- **THEN** every text that is not refused gives the same arguments as `/bin/sh` makes of it, and at least 100 are not refused

#### Scenario: Permission bypass in the arguments

- **WHEN** the default arguments of Orca turn permission prompts off
- **THEN** that is imported as a separate request and removed from the arguments

##### Example: bypass is separated

- **GIVEN** the default arguments `--dangerously-skip-permissions --model opus --permission-mode bypassPermissions`
- **WHEN** the settings are read
- **THEN** the arguments are `--model`, `opus` and the import requests permission bypass

#### Scenario: Arguments that are set to none

- **WHEN** Orca holds default arguments that are empty
- **THEN** that is different from having none set, and the preview offers to clear the arguments of Logos

##### Example: set, unset and refused

| Command | Default arguments | Imported arguments |
| ------- | ----------------- | ------------------ |
| (not set) | (not set) | (nothing to import) |
| (blank) | (not set) | (nothing to import) |
| `claude` | (not set) | (nothing to import) |
| (not set) | (empty) | none |
| `claude` | (empty) | none |
| (not set) | `--model $X` | (nothing to import, refused) |
| `claude --verbose` | (empty) | `--verbose` |

##### Example: arguments are cleared

- **GIVEN** Logos with the arguments `--model`, `opus`, and Orca settings whose arguments are set to none
- **WHEN** the preview is applied
- **THEN** the new value was shown as `(none)`, and Logos has no extra arguments

### Requirement: Changes are previewed before anything is applied

Logos SHALL show the current and the new value of every setting the import would change, and SHALL change nothing until the user applies the preview. Values equal to the current ones SHALL NOT be listed, and the two values of a listed change SHALL NOT read the same: arguments are quoted where their boundaries would be unclear, palettes of one name say how many colors differ, projects show their folder, and values that would still read the same are marked as different. A different program for `claude` restarts the open sessions once applied, and the preview SHALL say so. Every change SHALL be selected at first except permission bypass. Applying a change SHALL set only what Orca has a value for: settings edited after the preview was built, also the other direction of the padding, keep their values. A preview SHALL also be applicable with nothing selected, which saves nothing and shows the report.

#### Scenario: Building the preview

- **WHEN** the Orca settings are read
- **THEN** the preview lists the differences and leaves the settings of Logos as they are

##### Example: preview of three differences

- **GIVEN** default Logos settings, and Orca settings with theme `light`, font size 13, line height 1.3 and a request for permission bypass
- **WHEN** the preview is built
- **THEN** it lists the theme, the line height and the permission bypass, with only the permission bypass not selected, and the Logos settings are unchanged

#### Scenario: Applying a selection

- **WHEN** the user applies the preview
- **THEN** the selected changes take effect and the others do not

##### Example: one change turned off

- **GIVEN** a preview with a theme change, a line height change and a permission bypass request
- **WHEN** the theme change is turned off and the preview is applied
- **THEN** the line height is changed, and the theme and the permission bypass are not

#### Scenario: Values that look alike

- **WHEN** the current and the new value differ only in a detail
- **THEN** the preview shows the detail

##### Example: arguments, palettes and projects

| Setting | Current | New | Shown as |
| ------- | ------- | --- | -------- |
| arguments | `--name`, `a`, `b` | `--name`, `a b` | `--name a b` and `--name 'a b'` |
| arguments | `--name` | `--name`, (an empty argument) | `--name` and `--name ''` |
| arguments | (none) | `None` | `(none)` and `None` |
| arguments | (none) | `(none)` | `(none)` and `'(none)'` |
| dark palette | (none) | a palette named `Logos colors` | `Logos colors` and `Logos colors (another value)` |
| dark palette | `Mine` | `Mine` with two other ANSI colors | `Mine` and `Mine, 2 colors differ` |
| projects | (none) | `/work/a` named `A` | `0` and `1: adds A (/work/a)` |

#### Scenario: Report after applying

- **WHEN** the preview has been applied
- **THEN** the settings that were not imported and their reasons are still shown, with the changes the user turned off

##### Example: report is kept

- **GIVEN** a preview with a line height change and a bold weight that is not imported
- **WHEN** the preview is applied
- **THEN** the import has finished and the report still lists the bold weight with its reason

##### Example: a change that was not selected

- **GIVEN** a preview with a line height change and a theme change that is turned off
- **WHEN** the preview is applied
- **THEN** the report lists the app theme as not selected

##### Example: nothing selected

- **GIVEN** a preview whose only change is the permission bypass, which is not selected
- **WHEN** the preview is applied
- **THEN** no settings file is written, and the report lists the permission bypass as not selected

#### Scenario: Slot without a palette

- **WHEN** Orca is set to use no theme for a slot that has a palette in Logos
- **THEN** the preview offers to remove the palette

##### Example: palette is removed

- **GIVEN** Logos with a dark palette and no light one, and Orca settings with an empty theme for both slots
- **WHEN** the preview is applied
- **THEN** only the dark palette was listed, and Logos has no dark palette

### Requirement: The import is applied completely or not at all

Logos SHALL prepare the new files completely before it replaces the first one, and SHALL change the settings in effect only after all files are replaced. When a file cannot be prepared or replaced, it SHALL put the files it replaced back and report the failure. When a file cannot be put back either, it SHALL name the files that hold imported values instead of saying that nothing was changed. When a settings file that the import would write is a symbolic link, nothing SHALL be saved and the user SHALL be told which file it is: where a link leads can be a file of Orca, another settings file, or a place that does not exist yet. A replaced file SHALL keep its permissions and access list, and a file that the import creates SHALL be readable by the user only, before anything is written to it. Being killed between two replacements is not covered.

#### Scenario: Saving fails partway

- **WHEN** one of the settings files cannot be written
- **THEN** no change remains and the user sees that the import failed

##### Example: project list cannot be written

- **GIVEN** a preview with a line height change and a new project, and a project file that cannot be replaced
- **WHEN** the preview is applied
- **THEN** the import reports a failure, the files that were already replaced are put back, the line height is the previous one in memory and on disk, and the project list is unchanged

#### Scenario: Putting back fails too

- **WHEN** a file cannot be replaced and an earlier one cannot be put back
- **THEN** the user sees which files hold imported values

##### Example: terminal file stays behind

- **GIVEN** a preview with a line height change and a new project, a project file that cannot be replaced, and a terminal file that can be replaced only once
- **WHEN** the preview is applied
- **THEN** the import reports that `terminal.json` holds imported values, and the settings in effect are the previous ones

#### Scenario: Settings file that is a link

- **WHEN** a settings file that the import would write is a symbolic link
- **THEN** the import names the file and changes nothing

##### Example: linked files are left alone

- **GIVEN** a `terminal.json` that is a link to a file, which exists in one case and not in the other
- **WHEN** a line height and a theme change are applied
- **THEN** the import reports that `terminal.json` is a link, and the link, the place it leads to and the settings in effect are unchanged
