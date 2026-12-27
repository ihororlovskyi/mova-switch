#!/bin/sh
# Draws Resources/AppIcon.icns and Resources/GlassTile.png: scripts/generate-icon.sh [preview.png]
set -e

PROJECT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SOURCES="$PROJECT_ROOT/Sources"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
trap 'exit 1' HUP INT TERM

swiftc -O -parse-as-library -static -emit-library -emit-module -module-name MovaSwitchCore \
  -emit-module-path "$WORK/MovaSwitchCore.swiftmodule" -o "$WORK/libMovaSwitchCore.a" \
  "$SOURCES"/MovaSwitchCore/*.swift
swiftc -O -module-name GenerateIcon -I "$WORK" -L "$WORK" -lMovaSwitchCore -o "$WORK/generate-icon" \
  "$PROJECT_ROOT/scripts/generate-icon/main.swift" \
  "$SOURCES/MovaSwitch/UI/GlassIcon.swift" "$SOURCES/MovaSwitch/UI/StatusIcon.swift"
"$WORK/generate-icon" "$@"
