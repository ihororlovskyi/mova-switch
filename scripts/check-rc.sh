#!/bin/sh
# Checks the installed MovaSwitch by typing into a window of its own: scripts/check-rc.sh
# It covers a fix in both layouts, Cmd-Z, Enabled and the total after a restart. Leave the
# keyboard and the mouse alone for about 30 seconds. The terminal needs Accessibility.
# The checked copy keeps its words in an empty home folder. macOS gives it the real settings, so
# they are copied and put back while your own copy is not running.
set -e

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP="/Applications/MovaSwitch.app"
BUNDLE_ID="com.ihororlovskyi.mova-switch"

quit_app() {
  pkill -x MovaSwitch 2>/dev/null || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -x MovaSwitch >/dev/null || return 0
    sleep 0.5
  done
  echo "MovaSwitch does not quit." >&2
  return 1
}

# Right after a quit macOS can refuse to open the app once.
start_app() {
  open -g "$@" "$APP" || { sleep 2; open -g "$@" "$APP"; } || return 1
  sleep 3
}

# Stops before anything is typed when the app does not have the empty home folder.
start_checked_app() {
  start_app -n --env "HOME=$WORK/home" --env "CFFIXED_USER_HOME=$WORK/home"
  if ! ps eww -o command= -p "$(pgrep -x MovaSwitch)" | grep -Fq "CFFIXED_USER_HOME=$WORK/home"; then
    echo "MovaSwitch did not start with the empty home folder." >&2
    return 1
  fi
}

# Deleted first: an import keeps the keys that the copy does not have.
put_settings_back() {
  defaults delete "$BUNDLE_ID" 2>/dev/null || true
  defaults import "$BUNDLE_ID" "$WORK/settings.plist" &&
    defaults export "$BUNDLE_ID" "$WORK/restored.plist" &&
    cmp "$WORK/settings.plist" "$WORK/restored.plist"
}

finish() {
  STATUS=$?
  trap '' HUP INT TERM
  if ! quit_app || ! put_settings_back; then
    echo "The settings were not put back. Quit MovaSwitch and run:" >&2
    echo "defaults delete $BUNDLE_ID; defaults import $BUNDLE_ID $WORK/settings.plist" >&2
    rmdir "$LOCK"
    exit 1
  fi
  rm -rf "$WORK"
  start_app || STATUS=1
  rmdir "$LOCK"
  exit "$STATUS"
}

if ! pgrep -xf "$APP/Contents/MacOS/MovaSwitch" >/dev/null; then
  echo "Start $APP first." >&2
  exit 1
fi
codesign --verify --deep --strict "$APP"

# A second run would take the checked copy for your own.
LOCK="${TMPDIR:-/tmp}/mova-switch-check.lock"
if ! mkdir "$LOCK"; then
  echo "Another check is running. If not, remove $LOCK and try again." >&2
  exit 1
fi
trap 'rmdir "$LOCK"' EXIT
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"; rmdir "$LOCK"' EXIT
trap 'exit 1' HUP INT TERM
mkdir -p "$WORK/home/Library/Preferences"
swiftc -o "$WORK/check" "$PROJECT_ROOT/scripts/check-rc/main.swift"
"$WORK/check" ready

trap 'rm -rf "$WORK"; start_app; rmdir "$LOCK"' EXIT
quit_app
defaults export "$BUNDLE_ID" "$WORK/settings.plist"
plutil -lint -s "$WORK/settings.plist"
trap finish EXIT
start_checked_app
"$WORK/check" typing "$WORK/total"
# Words in the real folder would mean that the home folder was not used.
if [ ! -s "$WORK/home/Library/Application Support/$BUNDLE_ID/exceptions.txt" ]; then
  echo "FAIL  the exception is not in the empty home folder" >&2
  exit 1
fi
quit_app
start_checked_app
"$WORK/check" restarted "$(cat "$WORK/total")"
