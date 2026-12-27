## MODIFIED Requirements

### Requirement: The claude command is imported without a shell

Logos SHALL split the `claude` command and default arguments of Orca into a program and arguments without running a shell, with the words a shell would make of them. It SHALL expand only `~` alone or before `/` at the start of a word. It SHALL refuse a text whose meaning depends on a shell, a command that begins with an environment variable, also when that word is quoted, a command whose program starts another one, options that name one session or run `claude` without a terminal (`--session-id`, `--resume`, `-r`, `--continue`, `-c`, `--print`, `-p`), a `--` that ends the options, because Logos adds options of its own after them, and settings written inline as JSON, that is, an argument or its value after `=` that starts with `{` or `[`, because they can hold secrets. The programs that start another one are the shells `sh`, `bash`, `zsh`, `dash`, `ksh`, `csh`, `tcsh` and `fish`, and `env`, `nice`, `nohup`, `time`, `timeout`, `caffeinate`, `arch`, `sudo`, `doas`, `xargs`, `exec`, `command`, `eval`, `noglob` and `nocorrect`. Their names count in any case, and also when the program is a link that leads to one of them. This list cannot be complete, so a program whose name does not begin with `claude` SHALL also be refused when one of its arguments assigns a variable (`NAME=value`) or names a program of the list. A line break inside quotes is part of an argument. A refused text SHALL be reported as not imported with the reason that applies. When the command is refused, or its program is not on this Mac or not a file, the arguments in the command SHALL NOT be imported either; the default arguments are a setting of their own.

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

Logos SHALL show the current and the new value of every setting the import would change, and SHALL change nothing until the user applies the preview. Values equal to the current ones SHALL NOT be listed, and the two values of a listed change SHALL NOT read the same: arguments are quoted where their boundaries would be unclear, palettes of one name say how many colors differ, projects show their folder, and values that would still read the same are marked as different. A different program for `claude` restarts the open sessions once applied, and the preview SHALL say so. Every change SHALL be selected at first except permission bypass. Applying a change SHALL set only the values that the preview shows as different: other settings edited after the preview was built, also the other direction of the padding, keep their values, and a selected one gets the new value that the preview shows. A preview SHALL also be applicable with nothing selected or without any difference, which saves nothing and shows the report.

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

#### Scenario: Projects that are known already

- **WHEN** Orca has another name for a folder that is in the list
- **THEN** the list keeps its name, and the report says how many projects this concerns

##### Example: one folder under another name

- **GIVEN** a list with `/work/a` named `Alpha` and `/work/b` named `B`, and the projects `/work/a` named `Work A` and `/work/b` named `B` in Orca
- **WHEN** the preview is built
- **THEN** it has no change, and the report says that 1 project is in the list under another name

#### Scenario: Slot without a palette

- **WHEN** Orca is set to use no theme for a slot that has a palette in Logos
- **THEN** the preview offers to remove the palette

##### Example: palette is removed

- **GIVEN** Logos with a dark palette and no light one, and Orca settings with an empty theme for both slots
- **WHEN** the preview is applied
- **THEN** only the dark palette was listed, and Logos has no dark palette

### Requirement: The import is applied completely or not at all

Logos SHALL prepare the new files completely before it replaces the first one, and SHALL change the settings in effect only after all files are replaced. When a file cannot be prepared or replaced, it SHALL put the files it replaced back and report the failure. When a file cannot be put back either, it SHALL name the files that hold imported values instead of saying that nothing was changed, and SHALL keep what they held before in files beside them and name those. When a settings file that the import would write is a symbolic link, nothing SHALL be saved and the user SHALL be told which file it is: where a link leads can be a file of Orca, another settings file, or a place that does not exist yet. A replaced file SHALL keep its permissions and access list, and a file that the import creates SHALL be readable by the user only, before anything is written to it, also when its folder hands down an access list. Being killed between two replacements is not covered.

#### Scenario: Saving fails partway

- **WHEN** one of the settings files cannot be written
- **THEN** no change remains and the user sees that the import failed

##### Example: project list cannot be written

- **GIVEN** a preview with a line height change and a new project, and a project file that cannot be replaced
- **WHEN** the preview is applied
- **THEN** the import reports a failure, the files that were already replaced are put back, the line height is the previous one in memory and on disk, and the project list is unchanged

#### Scenario: Putting back fails too

- **WHEN** a file cannot be replaced and an earlier one cannot be put back
- **THEN** the user sees which files hold imported values and where the previous ones are

##### Example: terminal file stays behind

- **GIVEN** a preview with a line height change and a new project, a project file that cannot be replaced, and a terminal file that can be replaced only once
- **WHEN** the preview is applied
- **THEN** the import reports that `terminal.json` holds imported values and names a file beside it with the previous ones, which are also those in effect

#### Scenario: Settings file that is a link

- **WHEN** a settings file that the import would write is a symbolic link
- **THEN** the import names the file and changes nothing

##### Example: linked files are left alone

- **GIVEN** a `terminal.json` that is a link to a file, which exists in one case and not in the other
- **WHEN** a line height and a theme change are applied
- **THEN** the import reports that `terminal.json` is a link, and the link, the place it leads to and the settings in effect are unchanged
