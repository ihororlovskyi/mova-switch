#!/usr/bin/env sh
# Builds mova-switch from this clone and installs, updates, or removes it in /Applications.
#
#   ./install.sh [install]    build the current checkout and install it
#   ./install.sh update       pull the current branch, then install
#   ./install.sh uninstall    remove the app, its settings and permissions
set -e

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
NAME="mova-switch"
APP="/Applications/$NAME.app"
BUILD="$PROJECT_ROOT/build/$NAME.app"
BUNDLE_ID="com.ihororlovskyi.mova-switch"

# The signature hash: equal hashes mean the same build.
code_hash() {
  codesign -dvvv "$1" 2>&1 | sed -n 's/^CDHash=//p'
}

reset_permissions() {
  for SERVICE in ListenEvent PostEvent Accessibility; do
    tccutil reset "$SERVICE" "$BUNDLE_ID" >/dev/null 2>&1 || true
  done
}

install_app() {
  if ! command -v xcodegen >/dev/null 2>&1; then
    echo "XcodeGen is required: brew install xcodegen" >&2
    exit 1
  fi
  "$PROJECT_ROOT/scripts/build-app.sh"

  if [ -d "$APP" ] && [ "$(code_hash "$APP")" = "$(code_hash "$BUILD")" ]; then
    echo "$NAME is up to date."
    return
  fi

  pkill -x "$NAME" 2>/dev/null || true
  rm -rf "$APP"
  ditto "$BUILD" "$APP"
  # A new build has a new ad-hoc signature, so the old permissions no longer apply.
  reset_permissions
  open "$APP"
  echo "Installed $NAME. Allow it in System Settings > Privacy & Security > Input Monitoring and Accessibility, then reopen it."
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
    pkill -x "$NAME" 2>/dev/null || true
    rm -rf "$APP"
    defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
    reset_permissions
    echo "Removed $NAME."
    ;;
  *)
    echo "Usage: install.sh [install | update | uninstall]" >&2
    exit 1
    ;;
esac
