#!/bin/sh
# Writes a released version and its ZIP checksum into the Homebrew cask.
set -e

USAGE="usage: update-cask.sh <version> <sha256> <cask file>"
VERSION="${1:?$USAGE}"
SHA="${2:?$USAGE}"
CASK="${3:?$USAGE}"

if ! printf '%s\n' "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo "Not a version: $VERSION" >&2
  exit 1
fi
if ! printf '%s\n' "$SHA" | grep -Eq '^[0-9a-f]{64}$'; then
  echo "Not a SHA-256: $SHA" >&2
  exit 1
fi

UPDATED=$(mktemp)
trap 'rm -f "$UPDATED"' EXIT
sed -e "s/^  version \".*\"$/  version \"$VERSION\"/" \
  -e "s/^  sha256 \".*\"$/  sha256 \"$SHA\"/" "$CASK" > "$UPDATED"
# A cask in another format would otherwise stay on the old version without an error.
if ! grep -Fqx "  version \"$VERSION\"" "$UPDATED" || ! grep -Fqx "  sha256 \"$SHA\"" "$UPDATED"; then
  echo "No version and sha256 lines to update in $CASK" >&2
  exit 1
fi
cat "$UPDATED" > "$CASK"
echo "Updated $CASK to $VERSION"
