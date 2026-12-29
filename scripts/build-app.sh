#!/bin/sh
# Builds a Release app into build/MovaSwitch.app, or into the path given.
# Signed ad-hoc, or with the certificate in MOVASWITCH_SIGN_IDENTITY.
# MOVASWITCH_PRERELEASE (rc1) marks a release candidate; MOVASWITCH_SOURCE_DIR records the
# clone install.sh builds from, and build-release.sh sets MOVASWITCH_PUBLISHED, so the app
# can suggest the matching update command.
set -e

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DERIVED="$PROJECT_ROOT/build/DerivedData"
OUTPUT="${1:-$PROJECT_ROOT/build/MovaSwitch.app}"

xcodegen generate --spec "$PROJECT_ROOT/project.yml" --project "$PROJECT_ROOT" --quiet
xcodebuild build \
  -project "$PROJECT_ROOT/MovaSwitch.xcodeproj" \
  -scheme MovaSwitch \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DERIVED" \
  -quiet

rm -rf "$OUTPUT"
mkdir -p "$(dirname -- "$OUTPUT")"
cp -R "$DERIVED/Build/Products/Release/MovaSwitch.app" "$OUTPUT"

# About shows the commit only when the build is exactly that commit.
stamp() {
  plutil -insert "$1" -string "$2" "$OUTPUT/Contents/Info.plist"
}
BUILD_DATE=$(date +%Y-%m-%d)
if git -C "$PROJECT_ROOT" rev-parse --git-dir >/dev/null 2>&1 &&
  [ -z "$(git -C "$PROJECT_ROOT" status --porcelain)" ]; then
  stamp AppCommit "$(git -C "$PROJECT_ROOT" rev-parse --short=7 HEAD)"
  # install.sh compares builds: the same commit must give the same bytes on any day.
  if [ -n "${MOVASWITCH_SOURCE_DIR:-}" ]; then
    BUILD_DATE=$(git -C "$PROJECT_ROOT" log -1 --format=%cd --date=short)
  fi
fi
stamp AppBuildDate "$BUILD_DATE"
if [ -n "${MOVASWITCH_PRERELEASE:-}" ]; then
  stamp AppPrerelease "$MOVASWITCH_PRERELEASE"
fi
if [ -n "${MOVASWITCH_PUBLISHED:-}" ]; then
  stamp AppPublished "$MOVASWITCH_PUBLISHED"
fi
if [ -n "${MOVASWITCH_SOURCE_DIR:-}" ]; then
  stamp AppSourceDirectory "$MOVASWITCH_SOURCE_DIR"
fi
# The debug map names every source file by its full path on this Mac.
strip -S -x "$OUTPUT/Contents/MacOS/MovaSwitch" \
  "$OUTPUT/Contents/Frameworks/MovaSwitchCore.framework/Versions/A/MovaSwitchCore"
codesign --force --deep --sign "${MOVASWITCH_SIGN_IDENTITY:--}" "$OUTPUT"
echo "$OUTPUT"
