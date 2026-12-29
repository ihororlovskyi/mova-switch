#!/bin/sh
# Writes a released version and its ZIP checksum into the Homebrew cask.
# Tags after v0.0.3 have no "v", so the download link loses it too.
set -e

USAGE="usage: update-cask.sh <version> <sha256> <cask file>"
VERSION="${1:?$USAGE}"
SHA="${2:?$USAGE}"
CASK="${3:?$USAGE}"

is_version() {
  printf '%s\n' "$1" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'
}

if ! is_version "$VERSION"; then
  echo "Not a version: $VERSION" >&2
  exit 1
fi
if ! printf '%s\n' "$SHA" | grep -Eq '^[0-9a-f]{64}$'; then
  echo "Not a SHA-256: $SHA" >&2
  exit 1
fi

CURRENT=$(sed -n 's/^  version "\(.*\)"$/\1/p' "$CASK")
if ! is_version "$CURRENT"; then
  echo "No version line to update in $CASK" >&2
  exit 1
fi
# Rerunning an old release must not take the cask back.
if [ "$(printf '%s\n' "$CURRENT" "$VERSION" | sort -V | tail -n 1)" != "$VERSION" ]; then
  echo "$CASK already has $CURRENT, newer than $VERSION; nothing was changed."
  exit 0
fi

UPDATED=$(mktemp)
trap 'rm -f "$UPDATED"' EXIT
sed -e "s/^  version \".*\"$/  version \"$VERSION\"/" \
  -e "s/^  sha256 \".*\"$/  sha256 \"$SHA\"/" \
  -e 's|/releases/download/v#{version}/|/releases/download/#{version}/|' "$CASK" > "$UPDATED"
# A cask in another format would otherwise stay on the old version without an error.
if ! grep -Fqx "  version \"$VERSION\"" "$UPDATED" || ! grep -Fqx "  sha256 \"$SHA\"" "$UPDATED"; then
  echo "No version and sha256 lines to update in $CASK" >&2
  exit 1
fi
if ! grep -Fq '/releases/download/#{version}/' "$UPDATED"; then
  echo "No download link to update in $CASK" >&2
  exit 1
fi
cat "$UPDATED" > "$CASK"
echo "Updated $CASK to $VERSION"
