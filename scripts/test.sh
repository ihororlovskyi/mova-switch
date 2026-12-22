#!/bin/sh
# Runs the detector unit tests.
set -e

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

xcodegen generate --spec "$PROJECT_ROOT/project.yml" --project "$PROJECT_ROOT" --quiet
xcodebuild test \
  -project "$PROJECT_ROOT/MovaSwitch.xcodeproj" \
  -scheme MovaSwitch \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$PROJECT_ROOT/build/DerivedData" \
  -quiet
