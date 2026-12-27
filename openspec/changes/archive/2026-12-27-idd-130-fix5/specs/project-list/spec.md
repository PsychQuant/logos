## MODIFIED Requirements

### Requirement: Project folders are kept in an ordered list

Logos SHALL save an ordered list of project folders, each with a display name, and SHALL hold each folder at most once, also after loading a file that lists one twice. Paths that lead to one folder, through links or on a volume that ignores case, are the same folder. A `..` in a path is followed from where a link leads, as the file system does. Adding projects SHALL keep the existing entries and their order and append the new ones. When the list cannot be saved, it SHALL stay as it was and the user SHALL be told. A saved list SHALL be replaced as a whole, so that a failure halfway does not damage it. When its file is a link that the user made, the file it leads to is replaced, as for the other settings that are saved outside an import.

#### Scenario: Adding projects to an existing list

- **WHEN** projects are added and some of their folders are already in the list
- **THEN** existing entries keep their place and name, and only the new folders are appended

##### Example: one known and one new folder

- **GIVEN** a list with `/work/alpha` named `Alpha`
- **WHEN** `/work/alpha/` named `Renamed` and `/work/beta` named `Beta` are added
- **THEN** the list is `/work/alpha` named `Alpha`, then `/work/beta` named `Beta`, also after the list is loaded again

#### Scenario: A folder listed twice in the file

- **WHEN** the saved file holds one folder twice
- **THEN** the first entry is kept

##### Example: duplicate in the file

- **GIVEN** a file with `/work/alpha` named `First`, `/work/beta` named `Beta` and `/work/alpha/` named `Second`
- **WHEN** the list is loaded
- **THEN** it is `/work/alpha` named `First`, then `/work/beta` named `Beta`

##### Example: one folder under three names

- **GIVEN** a file that lists a folder `Alpha`, a link to it, and the same folder as `ALPHA` on a volume that ignores case
- **WHEN** the list is loaded
- **THEN** only the first entry is left

#### Scenario: Path with a parent folder

- **WHEN** the path of a project has a `..` in it
- **THEN** the saved path is the folder that the file system finds

##### Example: parent of a linked folder

- **GIVEN** a folder `link` that is a link to `archive/team`
- **WHEN** projects are made from `link/../repo` and from `/work/a/../b/`
- **THEN** their paths end in `archive/repo` and are `/work/b`

#### Scenario: The list cannot be saved

- **WHEN** a project is added and the file cannot be written
- **THEN** the list is unchanged and the failure is reported

##### Example: file that cannot be written

- **GIVEN** a list with `/work/alpha` whose file cannot be written
- **WHEN** `/work/beta` is added
- **THEN** adding fails and the list is `/work/alpha`
