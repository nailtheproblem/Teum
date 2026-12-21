#!/bin/bash
# Stage on the same volume so a failed copy cannot damage an existing install.
set -euo pipefail
source_app=${1:?Missing built app}
destination=${2:?Missing destination}
parent=$(dirname "$destination")
bundle_id() { /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist"; }
expected=$(bundle_id "$source_app")
if [[ -L "$destination" || ( -e "$destination" && "$(bundle_id "$destination" 2>/dev/null || true)" != "$expected" ) ]]; then
    echo "Another app or link exists at $destination. Choose another DEST." >&2
    exit 1
fi
if pgrep -x -u "$(id -u)" Teum >/dev/null; then
    echo "Quit Teum from its menu before installing." >&2
    exit 1
fi
mkdir -p "$parent"
stage=$(mktemp -d "$parent/.teum-install.XXXXXX")
cleanup() {
    if [[ -e "$stage/previous.app" && ! -e "$destination" ]]; then
        mv "$stage/previous.app" "$destination" || return 1
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
ditto "$source_app" "$stage/new.app"
codesign --verify --strict "$stage/new.app"
if [[ -e "$destination" ]]; then mv "$destination" "$stage/previous.app"; fi
mv "$stage/new.app" "$destination"
echo "Installed $destination"
if (( $# > 2 )); then
    open -g "$destination" --args "${@:3}"
else
    open -g "$destination"
fi
