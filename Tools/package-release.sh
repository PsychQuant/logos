#!/bin/bash
# Makes the download of Logos: build, sign, notarize, pack, unpack and check. Publishes nothing.
# usage: Tools/package-release.sh <Developer ID> <profile of the notary>
#        Tools/package-release.sh --check    a stand-in signature and no notary. Not for release.
set -euo pipefail
cd "$(dirname "$0")/.."
stop() { echo "✗ $*" >&2; exit 1; }
usage="usage: package-release.sh (<Developer ID> <profile of the notary> | --check)"
[[ $# == 1 && "$1" == --check || $# == 2 && "$1" =~ ^[0-9A-F]{40}$ && -n "$2" ]] || stop "$usage"

unchanged() {
    local changes
    changes="$(git status --porcelain)" || stop "git cannot tell whether the source has changes"
    [[ -z "$changes" ]] || stop "the source has changes that are not committed"
}

version="$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)"
build="$(plutil -extract CFBundleVersion raw -o - Info.plist)"
commit="$(git rev-parse HEAD)"
packages=.build/packages
mkdir -p "$packages"
if [[ "$1" == --check ]]; then
    for_release=false
    release="$packages/check-not-for-release"
    rm -rf "$release"
    signing=(--sign - --timestamp=none)
else
    for_release=true
    identity="$1" profile="$2"
    release="$packages/$version-$build"
    signing=(--sign "$identity" --timestamp)
    # Everything that can be known now, before minutes of building.
    [[ ! -e "$release" ]] || stop "$release is there already. New contents need a new build number."
    unchanged
    [[ "$(security find-identity -v -p codesigning)" == *"$identity"* ]] || stop "no certificate $identity in the keychain"
    xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 ||
        stop "the notary does not accept the profile $profile. Set it up with: xcrun notarytool store-credentials $profile"
fi

work="$(mktemp -d "$packages/.making-XXXXXX")"
trap 'rm -rf "$work"' EXIT

echo "→ Building Logos $version ($build) for Apple silicon and Intel"
swift=(swift build -c release --arch arm64 --arch x86_64 --product Logos)
"${swift[@]}"
products="$("${swift[@]}" --show-bin-path)"
app="$work/Logos.app"
Tools/assemble-app.sh "$products" "$app"

program="$app/Contents/MacOS/Logos"
codesign --remove-signature "$program"
# The Swift tools add the folders of this Mac where they keep libraries. Logos needs only those of macOS.
commands="$(otool -arch all -l "$program")"
while IFS= read -r folder; do
    [[ -z "$folder" || "$folder" == /usr/lib/swift ]] || install_name_tool -delete_rpath "$folder" "$program"
done <<<"$(awk '$1 == "cmd" { r = $2 == "LC_RPATH" } r && $1 == "path" { print $2 }' <<<"$commands" | sort -u)"
xcrun strip -S -x "$program"
codesign --force --options runtime --entitlements Resources/Logos.entitlements "${signing[@]}" "$app"
Tools/check-release.sh "$app"

if $for_release; then
    echo "→ Asking the notary of Apple, which takes some minutes"
    ditto -c -k --keepParent "$app" "$work/notary.zip"
    answer="$(xcrun notarytool submit "$work/notary.zip" --keychain-profile "$profile" --wait --output-format json)"
    [[ "$(plutil -extract status raw -o - - <<<"$answer")" == Accepted ]] || stop "the notary did not accept it: $answer"
    xcrun stapler staple -q "$app"
fi

# What counts is what comes out of the file that people download.
mkdir "$work/package" "$work/unpacked"
name="Logos-$version.zip"
ditto -c -k --keepParent "$app" "$work/package/$name"
ditto -x -k "$work/package/$name" "$work/unpacked"
if $for_release; then
    Tools/check-release.sh --public "$work/unpacked/Logos.app"
    unchanged
else
    Tools/check-release.sh "$work/unpacked/Logos.app"
fi
(cd "$work/package" && shasum -a 256 "$name" >SHA256SUMS)
[[ "$(git rev-parse HEAD)" == "$commit" ]] || stop "another commit was checked out meanwhile"

# mkdir is the one step that only one of two runs at the same time can do.
mkdir "$release" || stop "$release was made meanwhile"
mv "$work/package/$name" "$work/package/SHA256SUMS" "$release/"
if $for_release; then
    echo "✓ $release/$name from commit $commit. Nothing was published."
else
    echo "✓ $release/$name, with a stand-in signature: NOT for release"
fi
