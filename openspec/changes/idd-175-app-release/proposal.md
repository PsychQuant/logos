## Why

Logos could only be built from its source. Its former companion Logos Switch, which had downloads, is now a part of Logos and gets no new versions, so nobody could download what is new. PsychQuant/logos#175 makes Logos itself a download.

## What Changes

- One command makes a signed and notarized `Logos-<version>.zip` with its checksum. It checks the app before and after packing, and leaves nothing behind when a check fails.
- The app runs on Apple silicon and Intel, needs macOS 15, and has the licences of the code it contains.
- Logos declares that programs in it may control other apps and use the microphone, and says why.
- CI makes the same package with a stand-in signature, which cannot be released.
- The version is 0.3.0, in every place that states one.

## Non-Goals

- Publishing, which the maintainer decides each time.
- Updating itself.
- Other kinds of downloads, such as a disk image or Homebrew.

## Capabilities

### New Capabilities

- `app-release`: what a download of Logos contains, and what it has to pass

### Modified Capabilities

(none)

## Impact

- `Tools/assemble-app.sh`, `Tools/check-release.sh`, `Tools/package-release.sh`, `Makefile`, `.github/workflows/ci.yml`
- `Info.plist`, `TrackB-Info.plist`, `project.yml`, `Resources/Logos.entitlements`
- `README.md`, `CHANGELOG.md`, `CLAUDE.md`
