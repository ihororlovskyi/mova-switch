#!/bin/sh
# Builds a local release candidate of a clean commit into build/rc/MovaSwitch.app. No install.
# Candidates are signed with one certificate, so that macOS keeps the permissions between them.
# MOVASWITCH_SIGN_IDENTITY takes another one, or - for an ad-hoc signature.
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

# Ihor Orlovskyi Apps, self-signed: only its owner has the key.
IDENTITY=${MOVASWITCH_SIGN_IDENTITY:-6F1E8FF369386FA1119416700E2D41F0DDA487DF}
if [ "$IDENTITY" != - ]; then
  case "$(security find-identity -p codesigning)" in
    *"$IDENTITY"*) ;;
    *)
      echo "No certificate $IDENTITY in the keychain. Set MOVASWITCH_SIGN_IDENTITY to yours, or to - for an ad-hoc signature." >&2
      exit 1
      ;;
  esac
fi

# Compiled from a private copy of the commit, so edits made meanwhile cannot get in.
COMMIT=$(git -C "$PROJECT_ROOT" rev-parse HEAD)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
trap 'exit 1' HUP INT TERM
git clone --quiet --no-checkout "$PROJECT_ROOT" "$WORK/source"
git -C "$WORK/source" checkout --quiet --detach "$COMMIT"

unset MOVASWITCH_SOURCE_DIR MOVASWITCH_PUBLISHED
MOVASWITCH_SIGN_IDENTITY="$IDENTITY" MOVASWITCH_PRERELEASE="rc$NUMBER" "$WORK/source/scripts/build-app.sh" "$APP"
codesign --verify --deep --strict "$APP"
