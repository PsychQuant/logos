#!/bin/bash
# Puts Logos.app together from a build, for `make bundle` and for a release alike. Does not sign it.
# usage: Tools/assemble-app.sh <build products> <new Logos.app> [<checkouts of the packages>]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
products="$1" app="$2" packages="${3:-$root/.build/checkouts}"
contents="$app/Contents"

rm -rf "$app"
mkdir -p "$contents/MacOS" "$contents/Resources/Licenses"
install -m 755 "$products/Logos" "$contents/MacOS/Logos"
install -m 644 "$root/Info.plist" "$contents/Info.plist"
install -m 644 "$root/Resources/AppIcon.icns" "$contents/Resources/AppIcon.icns"
printf 'APPL????' > "$contents/PkgInfo"

# #99: the shaders of the terminal and the themes of the code viewer. The packages look for them here;
# without them an app that was made on another Mac crashes when a terminal opens.
for bundle in SwiftTerm_SwiftTerm Highlightr_Highlightr; do
    if [[ ! -d "$products/$bundle.bundle" ]]; then
        echo "✗ $bundle.bundle is not among the build products" >&2
        exit 1
    fi
done
for bundle in "$products"/*.bundle; do
    ditto "$bundle" "$contents/Resources/${bundle##*/}"
done
# Xcode 26 also puts the list of files that the shaders were made from there, with the folders of this Mac.
find "$contents/Resources/SwiftTerm_SwiftTerm.bundle" -name Shaders.dat -delete

install -m 644 "$root/LICENSE" "$contents/Resources/Licenses/Logos.txt"
for package in SwiftTerm Highlightr Yams; do
    install -m 644 "$packages/$package/LICENSE" "$contents/Resources/Licenses/$package.txt"
done
# highlight.js, which Highlightr brings along, has a licence of its own.
install -m 644 "$packages/Highlightr/src/assets/highlighter/LICENSE" "$contents/Resources/Licenses/highlight.js.txt"
