#!/bin/bash
# Checks a Logos.app as it would be downloaded, and says everything that is wrong with it.
# usage: Tools/check-release.sh [--public] <Logos.app>
#   --public: also what only a release has, the Developer ID and the ticket of the notary
set -uo pipefail
export LC_ALL=C
public=false
if [[ "${1:-}" == --public ]]; then public=true; shift; fi
app="${1:?usage: check-release.sh [--public] <Logos.app>}"
contents="$app/Contents"
program="$contents/MacOS/Logos"
wrong=0
bad() { echo "✗ $*" >&2; wrong=1; }

if ! plutil -lint -s "$contents/Info.plist"; then
    echo "✗ Info.plist cannot be read" >&2
    exit 1
fi
if ! lipo -archs "$program" >/dev/null 2>&1; then
    echo "✗ the program cannot be read" >&2
    exit 1
fi

value() { plutil -extract "$1" raw -o - "$contents/Info.plist" 2>/dev/null; }
[[ "$(value CFBundleIdentifier)" == app.getlogos.logos ]] || bad "the identifier is not app.getlogos.logos"
[[ "$(value CFBundleShortVersionString)" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || bad "the version is not like 1.2.3"
[[ "$(value CFBundleVersion)" =~ ^[1-9][0-9]*$ ]] || bad "the build is not a number"
[[ "$(value LSMinimumSystemVersion)" == 15.0 ]] || bad "it does not say that macOS 15 is enough"
says() {
    [[ "$(value "$1")" == "A program that runs in Logos, such as claude, wants to $2." ]] ||
        bad "$1 does not say that a program that runs in Logos wants to $2"
}
says NSAppleEventsUsageDescription "control another app"
says NSMicrophoneUsageDescription "use the microphone"

# What the app may ask for. Not read from Resources/Logos.entitlements, which is what it was signed with.
permissions="$(plutil -convert json -r -o - - \
    <<<'{"com.apple.security.automation.apple-events":true,"com.apple.security.device.audio-input":true}')"

for processor in arm64 x86_64; do
    if ! lipo "$program" -verify_arch "$processor" 2>/dev/null; then
        bad "the program does not run on $processor"
        continue
    fi
    if ! commands="$(otool -arch "$processor" -l "$program")" ||
        ! libraries="$(otool -arch "$processor" -L "$program" | sed -nE 's/^\t(.*) \(compatibility version .*$/\1/p')" ||
        ! folders="$(sed -nE 's/^ +path (.*) \(offset [0-9]+\)$/\1/p' <<<"$commands")" ||
        ! oldest="$(sed -nE 's/^ +minos (.*)$/\1/p' <<<"$commands")" || [[ -z "$libraries" ]]; then
        bad "the program for $processor cannot be read"
        continue
    fi
    [[ "$oldest" == 15.0 ]] || bad "the program for $processor needs macOS ${oldest:-(not stated)}"
    while IFS= read -r library; do
        case "$library" in
        /usr/lib/* | /System/Library/*) ;;
        *) bad "it needs $library, which macOS does not bring" ;;
        esac
    done <<<"$libraries"
    while IFS= read -r folder; do
        case "$folder" in
        "" | /usr/lib/swift) ;;
        *) bad "it looks for libraries in $folder" ;;
        esac
    done <<<"$folders"

    # Without a processor, codesign shows only the half that runs on this Mac.
    signature="$(codesign -d -a "$processor" --verbose=4 "$app" 2>&1)" || bad "no signature for $processor"
    grep -qE 'flags=0x[0-9a-f]+\([^)]*runtime' <<<"$signature" ||
        bad "the program for $processor is not signed with the hardened runtime"
    asked="$(codesign -d -a "$processor" --entitlements - --xml "$app" 2>/dev/null | plutil -convert json -r -o - - 2>/dev/null)" ||
        asked=""
    [[ -n "$asked" && "$asked" == "$permissions" ]] ||
        bad "the program for $processor asks for other permissions than to control apps and to use the microphone"
    if $public; then
        grep -q '^Authority=Developer ID Application: ' <<<"$signature" || bad "it is not signed with a Developer ID"
        grep -q '^Timestamp=' <<<"$signature" || bad "the signature has no time stamp of Apple"
    fi
done
codesign --verify --strict --deep --all-architectures "$app" || bad "the signature does not match"

resources="$contents/Resources"
for bundle in "$resources"/*.bundle; do
    case "${bundle##*/}" in
    SwiftTerm_SwiftTerm.bundle | Highlightr_Highlightr.bundle) ;;
    *) bad "${bundle##*/} is not known here. Say below what it must contain." ;;
    esac
done
# Where the packages look for them: Swift puts them into one of these two folders of the bundle.
is_there() { [[ -f "$1" && -s "$1" ]]; }
has() { is_there "$resources/$1/Contents/Resources/$2" || is_there "$resources/$1/$2" || bad "$2 is missing in $1"; }
has SwiftTerm_SwiftTerm.bundle default.metallib
# The theme that Highlightr starts with, and the one that Logos chooses.
for name in highlight.min.js pojoaque.min.css xcode.min.css; do has Highlightr_Highlightr.bundle "$name"; done
is_there "$resources/AppIcon.icns" || bad "the icon is missing"
for name in Logos SwiftTerm Highlightr highlight.js Yams; do
    is_there "$resources/Licenses/$name.txt" || bad "the licence of $name is missing"
done

found="$(grep -rlF /Users/ "$app")"
case $? in
0) while IFS= read -r file; do bad "a path of this Mac is in ${file#"$app/"}"; done <<<"$found" ;;
1) ;;
*) bad "the files could not be searched for paths of this Mac" ;;
esac

if $public; then
    xcrun stapler validate -q "$app" >/dev/null 2>&1 || bad "it does not carry the ticket of the notary"
    spctl --assess --type execute "$app" || bad "macOS would not open it after a download"
fi

if [[ $wrong == 0 ]]; then
    echo "✓ Logos $(value CFBundleShortVersionString) ($(value CFBundleVersion)) passes the check"
fi
exit $wrong
