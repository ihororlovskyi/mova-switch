#!/bin/sh
# Builds the app and packs it into build/MovaSwitch-v<version>.zip for a release.
set -e

VERSION="${1:?usage: build-release.sh <version>}"
PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP="$PROJECT_ROOT/build/MovaSwitch.app"
ZIP="$PROJECT_ROOT/build/MovaSwitch-v$VERSION.zip"

"$PROJECT_ROOT/scripts/build-app.sh"

BUILT=$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")
if [ "$BUILT" != "$VERSION" ]; then
  echo "The project builds version $BUILT, not $VERSION. Check project.yml." >&2
  exit 1
fi
codesign --verify --deep --strict "$APP"

rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
shasum -a 256 "$ZIP"
