#!/bin/bash
# Checks a Logos.app as it would be downloaded, and says everything that is wrong with it.
# usage: Tools/check-release.sh [--public] <Logos.app>
#   --public: also what only a release has, the Developer ID and the ticket of the notary
set -uo pipefail
export LC_ALL=C
root="$(cd "$(dirname "$0")/.." && pwd)"
public=false
if [[ "${1:-}" == --public ]]; then public=true; shift; fi
app="${1:?usage: check-release.sh [--public] <Logos.app>}"
contents="$app/Contents"
wrong=0
bad() { echo "✗ $*" >&2; wrong=1; }

if ! plutil -lint -s "$contents/Info.plist"; then
    echo "✗ no Info.plist that can be read" >&2
    exit 1
fi
value() { plutil -extract "$1" raw -o - "$contents/Info.plist" 2>/dev/null; }

[[ "$(value CFBundleIdentifier)" == app.getlogos.logos ]] || bad "the identifier is not app.getlogos.logos"
[[ "$(value CFBundleShortVersionString)" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || bad "the version is not like 1.2.3"
[[ "$(value CFBundleVersion)" =~ ^[1-9][0-9]*$ ]] || bad "the build is not a number"
[[ "$(value LSMinimumSystemVersion)" == 15.0 ]] || bad "it does not say that macOS 15 is enough"
for text in NSAppleEventsUsageDescription NSMicrophoneUsageDescription; do
    [[ -n "$(value "$text")" && "$(value "$text")" != *"Could not extract"* ]] || bad "$text is missing"
done

program="$contents/MacOS/Logos"
for processor in arm64 x86_64; do
    lipo "$program" -verify_arch "$processor" 2>/dev/null || bad "the program does not run on $processor"
done

while IFS= read -r library; do
    case "$library" in /usr/lib/* | /System/*) ;; *) bad "it needs $library, which macOS does not bring" ;; esac
done < <(otool -arch all -L "$program" | awk '/^\t/ { print $1 }' | sort -u)
while IFS= read -r folder; do
    case "$folder" in /usr/lib/swift | @*) ;; *) bad "it looks for libraries in $folder" ;; esac
done < <(otool -arch all -l "$program" | awk '$1 == "cmd" { r = $2 == "LC_RPATH" } r && $1 == "path" { print $2 }' | sort -u)

for bundle in SwiftTerm_SwiftTerm Highlightr_Highlightr; do
    [[ -n "$(find "$contents/Resources/$bundle.bundle" -type f 2>/dev/null)" ]] || bad "$bundle.bundle is missing"
done
[[ -s "$contents/Resources/AppIcon.icns" ]] || bad "the icon is missing"
for name in Logos SwiftTerm Highlightr Yams; do
    [[ -s "$contents/Resources/Licenses/$name.txt" ]] || bad "the licence of $name is missing"
done

while IFS= read -r file; do
    [[ -z "$file" ]] || bad "a path of this Mac is in ${file#"$app/"}"
done < <(grep -rlF /Users/ "$app")

codesign --verify --strict --deep --all-architectures "$app" || bad "the signature does not match"
signature="$(codesign -d --verbose=4 "$app" 2>&1)"
grep -qE 'flags=0x[0-9a-f]+\([^)]*runtime' <<<"$signature" || bad "it is not signed with the hardened runtime"
asked="$(codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -convert json -r -o - - 2>/dev/null)"
wanted="$(plutil -convert json -r -o - "$root/Resources/Logos.entitlements")"
[[ "$asked" == "$wanted" ]] || bad "it asks for other permissions than Resources/Logos.entitlements"

if $public; then
    grep -q '^Authority=Developer ID Application: ' <<<"$signature" || bad "it is not signed with a Developer ID"
    grep -q '^Timestamp=' <<<"$signature" || bad "the signature has no time stamp of Apple"
    xcrun stapler validate -q "$app" >/dev/null 2>&1 || bad "it does not carry the ticket of the notary"
    spctl --assess --type execute "$app" || bad "macOS would not open it after a download"
fi

if [[ $wrong == 0 ]]; then
    echo "✓ Logos $(value CFBundleShortVersionString) ($(value CFBundleVersion)) passes the check"
fi
exit $wrong
