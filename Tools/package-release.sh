#!/bin/bash
# Makes the download of Logos: build, sign, notarize, pack, unpack and check. Publishes nothing.
# usage: Tools/package-release.sh <Developer ID> <profile of the notary>
#        Tools/package-release.sh --check    a stand-in signature and no notary. Not for release.
set -euo pipefail
cd "$(dirname "$0")/.."
stop() { echo "✗ $*" >&2; exit 1; }
packages="$PWD/.build/packages"
mkdir -p "$packages"

if [[ $# == 1 && "$1" == --check ]]; then
    for_release=false
    name=check-not-for-release
    rm -rf "${packages:?}/$name"
    signing=(--sign - --timestamp=none)
elif [[ $# == 2 && "$1" =~ ^[0-9A-F]{40}$ && -n "$2" ]]; then
    for_release=true
    identity="$1" profile="$2"
    signing=(--sign "$identity" --timestamp)
    # Everything that can be known now, before minutes of building.
    commit="$(git rev-parse HEAD)"
    changes="$(git status --porcelain --untracked-files=normal)" ||
        stop "git cannot tell whether the source has changes"
    [[ -z "$changes" ]] || stop "the source has changes that are not committed"
    certificates="$(security find-identity -v -p codesigning)"
    [[ "$certificates" == *"$identity \"Developer ID Application: "* ]] ||
        stop "$identity is no Developer ID Application certificate in the keychain"
    xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 ||
        stop "the notary does not accept the profile $profile. Set it up with: xcrun notarytool store-credentials $profile"
else
    stop "usage: package-release.sh (<SHA-1 of the Developer ID> <profile of the notary> | --check)"
fi

work="$(mktemp -d "$packages/.making-XXXXXX")"
trap 'rm -rf "$work"' EXIT

if $for_release; then
    # From a copy of the commit, so that nothing that is edited meanwhile gets in. The packages in the
    # versions that were tested here, which git does not keep.
    source="$work/source"
    mkdir "$source"
    git archive --format=tar "$commit" | tar -xf - -C "$source"
    install -m 644 Package.resolved "$source/Package.resolved"
    versions=(--force-resolved-versions)
else
    source="$PWD"
    versions=()
fi
version="$(plutil -extract CFBundleShortVersionString raw -o - "$source/Info.plist")"
build="$(plutil -extract CFBundleVersion raw -o - "$source/Info.plist")"
if $for_release; then
    name="$version-$build"
    [[ ! -e "$packages/$name" ]] || stop "$packages/$name is there already. New contents need a new build number."
fi

echo "→ Building Logos $version ($build) for Apple silicon and Intel"
swift=(swift build --package-path "$source" ${versions[@]+"${versions[@]}"} -c release --arch arm64 --arch x86_64 --product Logos)
"${swift[@]}"
products="$("${swift[@]}" --show-bin-path)"
app="$work/Logos.app"
"$source/Tools/assemble-app.sh" "$products" "$app"

program="$app/Contents/MacOS/Logos"
codesign --remove-signature "$program"
# The Swift tools add the folders of this Mac where they keep libraries. Logos needs only those of macOS.
folders="$(otool -arch all -l "$program" | sed -nE 's/^ +path (.*) \(offset [0-9]+\)$/\1/p' | sort -u)"
while IFS= read -r folder; do
    [[ -z "$folder" || "$folder" == /usr/lib/swift ]] || install_name_tool -delete_rpath "$folder" "$program"
done <<<"$folders"
xcrun strip -S -x "$program"
codesign --force --options runtime --entitlements "$source/Resources/Logos.entitlements" "${signing[@]}" "$app"
"$source/Tools/check-release.sh" "$app"

if $for_release; then
    echo "→ Asking the notary of Apple, which takes some minutes"
    ditto -c -k --keepParent "$app" "$work/notary.zip"
    answer="$(xcrun notarytool submit "$work/notary.zip" --keychain-profile "$profile" --wait --output-format json)"
    [[ "$(plutil -extract status raw -o - - <<<"$answer")" == Accepted ]] || stop "the notary did not accept it: $answer"
    xcrun stapler staple -q "$app"
fi

# What counts is what comes out of the file that people download.
mkdir "$work/$name" "$work/unpacked"
zip="Logos-$version.zip"
ditto -c -k --keepParent "$app" "$work/$name/$zip"
ditto -x -k "$work/$name/$zip" "$work/unpacked"
if $for_release; then
    "$source/Tools/check-release.sh" --public "$work/unpacked/Logos.app"
else
    "$source/Tools/check-release.sh" "$work/unpacked/Logos.app"
fi
(cd "$work/$name" && shasum -a 256 "$zip" >SHA256SUMS)

# In one step, which fails when another run was faster.
mv "$work/$name" "$packages/"
if $for_release; then
    echo "✓ $packages/$name/$zip from commit $commit. Nothing was published."
else
    echo "✓ $packages/$name/$zip, with a stand-in signature: NOT for release"
fi
