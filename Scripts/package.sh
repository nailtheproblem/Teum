#!/bin/bash
# Only include the executable, app artwork, license, metadata and ad-hoc signature.
set -euo pipefail
source_app=${1:?Missing built app}
archive=${2:?Missing archive name}
stage=$(mktemp -d .build/package.XXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/Teum.app"
bin="$app/Contents/MacOS/Teum"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Artwork" dist
cp "$source_app/Contents/Info.plist" "$app/Contents/"
cp "$source_app/Contents/Resources/Teum.icns" LICENSE "$app/Contents/Resources/"
cp "$source_app/Contents/Resources/Artwork/"{day,dusk,icons}.png "$app/Contents/Resources/Artwork/"
xcrun lipo -create .build/bin/{arm64,x86_64}/Teum -output "$bin"
xcrun lipo "$bin" -verify_arch arm64 x86_64
codesign --force --sign - --options runtime --timestamp=none "$app"
codesign --verify --strict --all-architectures "$app"
if LC_ALL=C grep -aFq "$HOME/" "$bin"; then
    echo "A local home path was embedded in the binary." >&2
    exit 1
fi
ditto -c -k --norsrc --noextattr --keepParent "$app" "$stage/$archive"
mv "$stage/$archive" "dist/$archive"
(cd dist && shasum -a 256 "$archive" > "$archive.sha256" && shasum -a 256 -c "$archive.sha256")
