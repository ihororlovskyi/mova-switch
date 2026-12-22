#!/bin/sh
# Builds an ad-hoc signed Release app into build/mova-switch.app.
set -e

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DERIVED="$PROJECT_ROOT/build/DerivedData"
OUTPUT="$PROJECT_ROOT/build/mova-switch.app"

xcodegen generate --spec "$PROJECT_ROOT/project.yml" --project "$PROJECT_ROOT" --quiet
xcodebuild build \
  -project "$PROJECT_ROOT/MovaSwitch.xcodeproj" \
  -scheme MovaSwitch \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DERIVED" \
  -quiet

rm -rf "$OUTPUT"
cp -R "$DERIVED/Build/Products/Release/mova-switch.app" "$OUTPUT"
codesign --force --deep --sign - "$OUTPUT"
echo "$OUTPUT"
