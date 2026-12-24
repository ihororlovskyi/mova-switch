#!/bin/sh
# Builds a local release candidate of a clean commit into build/rc/MovaSwitch.app. No install.
set -e

NUMBER="${1:?usage: build-rc.sh <number>}"
PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP="$PROJECT_ROOT/build/rc/MovaSwitch.app"

case "$NUMBER" in
  *[!0-9]* | 0*)
    echo "Not a release candidate number: $NUMBER" >&2
    exit 1
    ;;
esac
if [ -n "$(git -C "$PROJECT_ROOT" status --porcelain)" ]; then
  echo "Commit or remove the changes first: a release candidate is built from a clean commit." >&2
  exit 1
fi

COMMIT=$(git -C "$PROJECT_ROOT" rev-parse --short=7 HEAD)
unset MOVASWITCH_SOURCE_DIR
MOVASWITCH_PRERELEASE="rc$NUMBER" "$PROJECT_ROOT/scripts/build-app.sh" "$APP"
# The tree or HEAD may have changed while compiling: such a build is not of the commit.
if [ "$(git -C "$PROJECT_ROOT" rev-parse --short=7 HEAD)" != "$COMMIT" ] ||
  [ -n "$(git -C "$PROJECT_ROOT" status --porcelain)" ] ||
  [ "$(plutil -extract AppCommit raw "$APP/Contents/Info.plist" 2>/dev/null)" != "$COMMIT" ]; then
  rm -rf "$APP"
  echo "The sources changed during the build; nothing was kept. Run it again." >&2
  exit 1
fi
codesign --verify --deep --strict "$APP"
