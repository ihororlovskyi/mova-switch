#!/bin/sh
# Runs the unit tests and prints how many passed, were skipped and failed.
set -e

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
RESULTS="$PROJECT_ROOT/build/Tests.xcresult"

xcodegen generate --spec "$PROJECT_ROOT/project.yml" --project "$PROJECT_ROOT" --quiet
rm -rf "$RESULTS"
STATUS=0
xcodebuild test \
  -project "$PROJECT_ROOT/MovaSwitch.xcodeproj" \
  -scheme MovaSwitch \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$PROJECT_ROOT/build/DerivedData" \
  -resultBundlePath "$RESULTS" \
  -quiet || STATUS=$?

SUMMARY=$(mktemp)
trap 'rm -f "$SUMMARY"' EXIT

count() {
  plutil -extract "$1" raw -expect integer "$SUMMARY"
}

# xcodebuild can end with 0 and leave no readable results: that is not a pass.
if ! xcrun xcresulttool get test-results summary --path "$RESULTS" > "$SUMMARY" ||
  ! PASSED=$(count passedTests) || ! SKIPPED=$(count skippedTests) || ! FAILED=$(count failedTests); then
  echo "No readable test results in $RESULTS" >&2
  [ "$STATUS" -ne 0 ] || STATUS=1
  exit "$STATUS"
fi
echo "Tests: $PASSED passed, $SKIPPED skipped, $FAILED failed"
if [ "$STATUS" -eq 0 ] && { [ "$FAILED" -ne 0 ] || [ "$PASSED" -eq 0 ]; }; then
  STATUS=1
fi
exit "$STATUS"
