#!/usr/bin/env sh
# Builds MovaSwitch from this clone and installs, updates, or removes it in /Applications.
#
#   ./install.sh [install]    build the current checkout and install it
#   ./install.sh update       pull the current branch, then install
#   ./install.sh uninstall    remove the app, its settings and permissions
set -e

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
NAME="MovaSwitch"
APP="/Applications/$NAME.app"
STAGING="/Applications/.$NAME.install"
BUILD="$PROJECT_ROOT/build/$NAME.app"
BUNDLE_ID="com.ihororlovskyi.mova-switch"

# The signature hash: equal hashes mean the same build.
code_hash() {
  codesign -dvvv "$1" 2>&1 | sed -n 's/^CDHash=//p'
}

# The code requirement macOS stores with a permission.
requirement() {
  codesign -dr - "$1" 2>/dev/null | sed -n 's/^.*designated => //p'
}

# Stops when the path holds another app with the same name.
check_owner() {
  if [ -e "$APP" ] && [ "$(plutil -extract CFBundleIdentifier raw "$APP/Contents/Info.plist" 2>/dev/null)" != "$BUNDLE_ID" ]; then
    echo "$APP is not this app; nothing was changed." >&2
    exit 1
  fi
}

# An install cut off halfway puts the previous app back.
clean_up() {
  if [ ! -e "$APP" ] && [ -e "$STAGING/previous.app" ]; then
    mv "$STAGING/previous.app" "$APP"
  fi
  rm -rf "$STAGING"
}

# The staging folder is also the lock: mkdir fails while another run holds it.
lock() {
  if ! mkdir "$STAGING"; then
    echo "Another install or uninstall is running. If not, remove $STAGING and try again." >&2
    exit 1
  fi
  trap clean_up EXIT
  trap 'exit 1' HUP INT TERM
}

reset_permissions() {
  for SERVICE in ListenEvent PostEvent Accessibility; do
    tccutil reset "$SERVICE" "$BUNDLE_ID" >/dev/null 2>&1 || true
  done
}

install_app() {
  check_owner
  if ! command -v xcodegen >/dev/null 2>&1; then
    echo "XcodeGen is required: brew install xcodegen" >&2
    exit 1
  fi
  lock
  MOVASWITCH_PUBLISHED= MOVASWITCH_PRERELEASE= MOVASWITCH_SOURCE_DIR="$PROJECT_ROOT" "$PROJECT_ROOT/scripts/build-app.sh"

  if [ -d "$APP" ] && [ "$(code_hash "$APP")" = "$(code_hash "$BUILD")" ]; then
    echo "$NAME is up to date."
    return
  fi

  # Copy first: a failed copy leaves the installed app in place.
  ditto "$BUILD" "$STAGING/$NAME.app"
  check_owner
  pkill -x "$NAME" 2>/dev/null || true
  REQUIREMENT=
  if [ -e "$APP" ]; then
    REQUIREMENT=$(requirement "$APP")
    mv "$APP" "$STAGING/previous.app"
  fi
  mv "$STAGING/$NAME.app" "$APP"
  # The permissions apply only while the new build meets the requirement of the old one.
  # An ad-hoc signature is new in every build, so there the old permissions are of no use.
  if [ -n "$REQUIREMENT" ] && codesign --verify -R="$REQUIREMENT" "$APP" 2>/dev/null; then
    NEXT="Its permissions stay."
  else
    reset_permissions
    NEXT="Allow it in System Settings > Privacy & Security > Input Monitoring and Accessibility, then reopen it."
  fi
  open "$APP"
  echo "Installed $NAME. $NEXT"
}

case "${1:-install}" in
  install)
    install_app
    ;;
  update)
    git -C "$PROJECT_ROOT" pull --ff-only
    # The pull may have changed this script.
    exec "$PROJECT_ROOT/install.sh" install
    ;;
  uninstall)
    lock
    check_owner
    pkill -x "$NAME" 2>/dev/null || true
    rm -rf "$APP"
    defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
    rm -rf "$HOME/Library/Application Support/$BUNDLE_ID"
    reset_permissions
    echo "Removed $NAME."
    ;;
  *)
    echo "Usage: install.sh [install | update | uninstall]" >&2
    exit 1
    ;;
esac
