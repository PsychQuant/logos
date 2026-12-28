# app-release Specification

## Purpose

Defines what a download of Logos contains and what it has to pass before it may be offered. It exists so that a download starts on a Mac that has never seen the source.

## Requirements

### Requirement: A download holds everything it needs

The app in a download SHALL run on Apple silicon and on Intel with macOS 15 or later. It SHALL need no library that macOS does not bring, and SHALL look for libraries in no folder but that of the system. It SHALL contain the resources of the packages it is made of, among them the shaders of the terminal and the highlighter of the code viewer, its icon, and the licence of Logos and of everything it brings along. An app for development SHALL be put together the same way. No file in it SHALL contain a path below `/Users/`. The check SHALL look at the program for each processor by itself, and SHALL fail when it cannot look.

#### Scenario: An app that is not complete

- **WHEN** an app that lacks something, or names a folder of the Mac it was made on, is checked
- **THEN** the check fails and says what is wrong

##### Example: one thing wrong at a time

- **GIVEN** an app that passes the check
- **WHEN** one of these is changed and the app is signed again: the shaders or the highlighter are removed, a resource bundle is added that the check does not know, the licences or one of them are removed, the icon is removed, the program runs on one kind of processor only, needs macOS 26 on one of them, looks for libraries in Xcode or next to the app, or needs one that is not there, or a file says `/Users/someone/logos`
- **THEN** the check fails each time and names the resource, the licence, the icon, the processor, the folder, the library or the file

---
### Requirement: The signature is that of the release

A download SHALL be signed with the hardened runtime. It SHALL ask for exactly two things, to control other apps and to use the microphone, and SHALL say for both that a program that runs in Logos wants it. This SHALL hold for each processor. A download for the public SHALL be signed with a Developer ID, notarized by Apple, and SHALL carry the ticket itself, so that a Mac without a connection can verify it.

#### Scenario: A signature that is not right

- **WHEN** an app was changed after signing, lacks the hardened runtime, or asks for something else
- **THEN** the check fails

##### Example: changed, soft and curious

- **GIVEN** an app that passes the check
- **WHEN** a file in it is changed after signing, or it is signed without the hardened runtime, with the permission for debugging as well or without that for the microphone, or a text says only that Logos wants something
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

One command SHALL build the app, sign it, have it notarized, pack it as `Logos-<version>.zip`, unpack that file, check what comes out and write its SHA-256 checksum. It SHALL NOT publish anything. Before it builds, it SHALL stop when the certificate or the access to the notary is missing, when the source has changes that are not committed or this cannot be told, or when the same version and build was packed before. It SHALL stop as well when the app has another identifier than Logos or a version that is not made of three numbers, and when the source changed while it was packing. A package for release SHALL never be replaced. When a step fails, no package of that run SHALL be left behind. When asked for a check only, it SHALL use a stand-in signature, need no certificate, notary or committed source, replace the package of the last check before it builds, and say that the result must not be released.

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
