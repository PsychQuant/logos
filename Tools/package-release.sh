#!/bin/bash
# Makes the download of Logos: build, sign, notarize, pack, unpack and check. Publishes nothing.
# usage: Tools/package-release.sh <Developer ID> <profile of the notary>
#        Tools/package-release.sh -     a stand-in signature and no notary, for CI. Not for release.
set -euo pipefail
cd "$(dirname "$0")/.."
identity="${1:?usage: package-release.sh (<Developer ID> <profile of the notary> | -)}"
stop() { echo "✗ $*" >&2; exit 1; }

version="$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)"
build="$(plutil -extract CFBundleVersion raw -o - Info.plist)"
packages=.build/packages
if [[ "$identity" == - ]]; then
    release="$packages/check-not-for-release"
    signing=(--sign - --timestamp=none) check=()
else
    profile="${2:?the profile of the notary is missing}"
    release="$packages/$version-$build"
    signing=(--sign "$identity" --timestamp) check=(--public)
    # Everything that can be known now, before minutes of building.
    [[ ! -e "$release" ]] || stop "$release is there already. New contents need a new build number."
    [[ -z "$(git status --porcelain)" ]] || stop "the source has changes that are not committed"
    [[ "$(security find-identity -v -p codesigning)" == *"$identity"* ]] || stop "no certificate $identity in the keychain"
    xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 ||
        stop "the notary does not accept the profile $profile. Set it up with: xcrun notarytool store-credentials $profile"
fi
commit="$(git rev-parse HEAD)"

mkdir -p "$packages"
work="$(mktemp -d "$packages/.making-XXXXXX")"
trap 'rm -rf "$work"' EXIT

echo "→ Building Logos $version ($build) for Apple silicon and Intel"
swift=(swift build -c release --arch arm64 --arch x86_64 --product Logos)
"${swift[@]}"
app="$work/Logos.app"
Tools/assemble-app.sh "$("${swift[@]}" --show-bin-path)" "$app"

program="$app/Contents/MacOS/Logos"
codesign --remove-signature "$program"
# The Swift tools add the folders of this Mac where they keep libraries. Logos needs none of them.
while IFS= read -r folder; do
    case "$folder" in /usr/lib/swift | @*) ;; *) install_name_tool -delete_rpath "$folder" "$program" ;; esac
done < <(otool -arch all -l "$program" | awk '$1 == "cmd" { r = $2 == "LC_RPATH" } r && $1 == "path" { print $2 }' | sort -u)
xcrun strip -S -x "$program"
codesign --force --options runtime --entitlements Resources/Logos.entitlements "${signing[@]}" "$app"
Tools/check-release.sh "$app"

if [[ "$identity" != - ]]; then
    echo "→ Asking the notary of Apple, which takes some minutes"
    ditto -c -k --keepParent "$app" "$work/notary.zip"
    answer="$(xcrun notarytool submit "$work/notary.zip" --keychain-profile "$profile" --wait --output-format json)"
    if [[ "$(plutil -extract status raw -o - - <<<"$answer")" != Accepted ]]; then
        stop "the notary did not accept it: $answer"
    fi
    xcrun stapler staple -q "$app"
fi

# What counts is what comes out of the file that people download.
mkdir "$work/package" "$work/unpacked"
name="Logos-$version.zip"
ditto -c -k --keepParent "$app" "$work/package/$name"
ditto -x -k "$work/package/$name" "$work/unpacked"
Tools/check-release.sh ${check[@]+"${check[@]}"} "$work/unpacked/Logos.app"
(cd "$work/package" && shasum -a 256 "$name" >SHA256SUMS)

[[ "$(git rev-parse HEAD)" == "$commit" ]] || stop "another commit was checked out meanwhile"
if [[ "$identity" == - ]]; then
    rm -rf "$release"
else
    [[ -z "$(git status --porcelain)" ]] || stop "the source changed meanwhile"
fi
mv "$work/package" "$release"
if [[ "$identity" == - ]]; then
    echo "✓ $release/$name, with a stand-in signature: NOT for release"
else
    echo "✓ $release/$name from commit $commit. Nothing was published."
fi
