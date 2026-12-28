## MODIFIED Requirements

### Requirement: A download holds everything it needs

The app in a download SHALL run on Apple silicon and on Intel with macOS 15 or later, and SHALL state 15.0 as the lowest version, also in the program for each processor. It SHALL need no library that macOS does not bring, and SHALL look for libraries in no folder but that of the system. It SHALL contain the resources of the packages it is made of, among them the shaders of the terminal and the highlighter and themes of the code viewer, in the place where the package looks for them, its icon, and the licence of Logos and of everything it brings along. `Shaders.dat`, the list of files that the shaders were made from, which Xcode 26 leaves among the resources, SHALL NOT be put into it. An app for development SHALL be put together the same way. No file in it SHALL contain a path below `/Users/`. The check SHALL look at the program for each processor by itself, and SHALL fail when it cannot look.

#### Scenario: An app that is not complete

- **WHEN** an app that lacks something, or names a folder of the Mac it was made on, is checked
- **THEN** the check fails and says what is wrong

##### Example: one thing wrong at a time

- **GIVEN** an app that passes the check
- **WHEN** one of these is changed and the app is signed again: the shaders, the highlighter or the theme that Logos uses are removed, the shaders are moved to another folder, a resource bundle is added that the check does not know, the licences or one of them are removed, the icon is removed, the program runs on one kind of processor only, needs macOS 26 on one of them, looks for libraries in Xcode, next to the app or in a folder with a space in its name, or needs one that is not there, or a file says `/Users/someone/logos`
- **THEN** the check fails each time and names the resource, the licence, the icon, the processor, the folder, the library or the file

#### Scenario: Something a build leaves behind

- **WHEN** an app is put together from a build that left such a list among the resources
- **THEN** the app does not contain it

##### Example: the list of files of the shaders

- **GIVEN** a build with `Shaders.dat` in the bundle of `SwiftTerm`, which names a folder below `/Users/`
- **WHEN** the app is put together and signed
- **THEN** it passes the check and does not contain that file
