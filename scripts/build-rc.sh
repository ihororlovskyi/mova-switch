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

# Compiled from a private copy of the commit, so edits made meanwhile cannot get in.
COMMIT=$(git -C "$PROJECT_ROOT" rev-parse HEAD)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
trap 'exit 1' HUP INT TERM
git clone --quiet --no-checkout "$PROJECT_ROOT" "$WORK/source"
git -C "$WORK/source" checkout --quiet --detach "$COMMIT"

unset MOVASWITCH_SOURCE_DIR MOVASWITCH_PUBLISHED
MOVASWITCH_PRERELEASE="rc$NUMBER" "$WORK/source/scripts/build-app.sh" "$APP"
codesign --verify --deep --strict "$APP"
