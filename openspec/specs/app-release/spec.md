# app-release Specification

## Purpose

Defines what a download of Logos contains and what it has to pass before it may be offered. It exists so that a download starts on a Mac that has never seen the source.

## Requirements

### Requirement: A download holds everything it needs

The app in a download SHALL run on Apple silicon and on Intel with macOS 15 or later. It SHALL need no library that macOS does not bring, and SHALL look for libraries in no folder outside of itself and the system. It SHALL contain the resources of the packages it is made of, its icon, and the licence of Logos and of every such package. No file in it SHALL contain a path below `/Users/`.

#### Scenario: An app that is not complete

- **WHEN** an app that lacks something, or names a folder of the Mac it was made on, is checked
- **THEN** the check fails and says what is wrong

##### Example: one thing wrong at a time

- **GIVEN** an app that passes the check
- **WHEN** one of these is changed and the app is signed again: a resource bundle of `SwiftTerm` or `Highlightr` is removed, the licences are removed, the icon is removed, the program runs on one kind of processor only, looks for libraries in Xcode or needs one that is not there, or a file says `/Users/someone/logos`
- **THEN** the check fails each time and names the bundle, the licences, the icon, the processor, the folder, the library or the file

---
### Requirement: The signature is that of the release

A download SHALL be signed with the hardened runtime. It SHALL ask for exactly two things, to control other apps and to use the microphone, and SHALL say for both that a program in Logos wants it. A download for the public SHALL be signed with a Developer ID, notarized by Apple, and SHALL carry the ticket itself, so that a Mac without a connection can verify it.

#### Scenario: A signature that is not right

- **WHEN** an app was changed after signing, lacks the hardened runtime, or asks for something else
- **THEN** the check fails

##### Example: changed, soft and curious

- **GIVEN** an app that passes the check
- **WHEN** a file in it is changed after signing, or it is signed without the hardened runtime, or with the permission for debugging as well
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

One command SHALL build the app, sign it, have it notarized, pack it as `Logos-<version>.zip`, unpack that file, check what comes out and write its SHA-256 checksum. It SHALL NOT publish anything. Before it builds, it SHALL stop when the certificate or the access to the notary is missing, when the source has changes that are not committed, or when the version was packed before. When a step fails, no package SHALL be left behind. With a stand-in signature it SHALL do the same except for the notary, and SHALL say that the result must not be released.

#### Scenario: Packing for a check

- **WHEN** the command runs with a stand-in signature
- **THEN** the package passes the check and is marked as not for release

No executable check: it builds the whole app for two processors, which takes minutes. CI runs the command itself on every push.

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
