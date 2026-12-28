# app-release Specification

## Purpose

Defines what a download of Logos contains and what it has to pass before it may be offered. It exists so that a download starts on a Mac that has never seen the source.

## Requirements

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

---
### Requirement: The signature is that of the release

A download SHALL be signed with the hardened runtime. It SHALL ask for exactly two things, to control other apps and to use the microphone, and SHALL explain each with its own sentence: "A program that runs in Logos, such as claude, wants to control another app." and "A program that runs in Logos, such as claude, wants to use the microphone." This SHALL hold for each processor. A download for the public SHALL be signed with a Developer ID, notarized by Apple, and SHALL carry the ticket itself, so that a Mac without a connection can verify it.

#### Scenario: A signature that is not right

- **WHEN** an app was changed after signing, lacks the hardened runtime, or asks for something else
- **THEN** the check fails

##### Example: changed, soft and curious

- **GIVEN** an app that passes the check
- **WHEN** a file in it is changed after signing, or it is signed without the hardened runtime, with the permission for debugging as well or without that for the microphone, or the text for the microphone is missing, says only that Logos wants it, or is or contains that of the other permission
- **THEN** the check fails each time

#### Scenario: A stand-in signature

- **WHEN** an app is checked as one for the public and has no Developer ID or no ticket
- **THEN** the check fails

##### Example: only for CI

- **GIVEN** an app with a stand-in signature that passes the check
- **WHEN** it is checked as one for the public
- **THEN** the check fails

---
### Requirement: One command makes the download

One command SHALL build the app, sign it, have it notarized, pack it as `Logos-<version>.zip`, unpack that file, check what comes out and write its SHA-256 checksum. It SHALL NOT publish anything. A release SHALL be built from a copy of the commit, so that nothing that is edited meanwhile gets in. Before it builds, the command SHALL stop when the Developer ID, which is named by its SHA-1, or the access to the notary is missing, when the source has changes that are not committed or this cannot be told, or when a package of the same version and build is in `.build/packages`. It SHALL take the versions of the packages that Logos uses from this Mac at the same moment as the source. It SHALL stop as well when the app has another identifier than Logos, a version that is not made of three numbers or a build that is not a whole number. A package for release SHALL never be replaced. A package SHALL appear in its place complete or not at all. When asked for a check only, the command SHALL use a stand-in signature and the source as it is, need no certificate, notary or commit, remove the package of the last check first, and say that the result must not be released.

#### Scenario: Packing for a check

- **WHEN** the command is asked for a check only
- **THEN** the package passes the check and is marked as not for release

##### Example: a check in CI

- **GIVEN** a source as CI checks it out
- **WHEN** `make package-check` runs
- **THEN** it says `NOT for release`, and the checksum beside `Logos-<version>.zip` is right

---
### Requirement: One version everywhere

The version of the app, of the app for the interface tests and of the project file SHALL be the same as the newest version in the changelog.

#### Scenario: The places that state the version

- **WHEN** the tests run
- **THEN** they fail unless all places state the same version and the same build

##### Example: the version of this release

- **GIVEN** the changelog names 0.3.0 as its newest version
- **WHEN** the files are compared
- **THEN** `Info.plist`, `TrackB-Info.plist` and `project.yml` say 0.3.0 and the same build
