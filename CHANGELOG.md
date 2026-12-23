# Changelog

## 0.0.2 - Unreleased

### Fixed

1. A release now updates the Homebrew cask, so `brew upgrade` finds the new version.
   Without access to the tap the release stops before anything is published.

## 0.0.1 - 2026-12-23

First prototype.

### Added

1. Menu bar app with an Enabled toggle, a correction counter, permission status
   and a shortcut to the Privacy & Security settings.
2. Listen-only keyboard event tap that collects the current word in memory.
3. Pure wrong-layout detector for English and Ukrainian (Ukrainian and
   Ukrainian-PC layouts) backed by the macOS spell checker.
4. Word replacement with synthetic key events and input source switching.
5. Short words the dictionary misjudges (`wt` -> `це`, `еру` -> `the`) are fixed;
   single letters and ambiguous words are fixed together with the next word.
6. Fixes stay off, with a line in the menu, while a spelling dictionary is missing.
7. Temporary app icon and `install.sh` with `install`, `update` and `uninstall`.
8. Homebrew cask and a release built from the version tag.
