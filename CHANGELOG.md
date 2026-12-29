# Changelog

## 0.0.4 - Not released

### Added

1. **Corrections total** in the menu: the fixes of all sessions, without the undone ones. It starts
   from the fixes in the correction history.

### Changed

1. About shows the version with `v` and no longer has a license line.
2. The button that repeats the check in the Check for Updates window is called **Check Again**.
3. Release tags have no `v`: `0.0.4` instead of `v0.0.4`.

### Removed

1. **Show in Dock** in Settings.

### Fixed

1. The version in the About row of the menu is readable on a dark menu.

## 0.0.3 - 2026-12-28

Includes the changes of 0.0.2, which was not released on its own.

### Added

1. Cmd-Z right after a fix brings back the typed text and the layout, and the word is not
   fixed again. It works until the next key press or click, for 10 seconds at most.
2. Settings lists these exceptions and removes them. They are saved on this Mac only.
3. **Show in Dock** in Settings, off by default: the Dock icon shows the current layout and the
   number of fixes.

### Changed

1. New app icon: blue glass with the A and Ї keys.
2. The menu bar icon shows the current layout: the A or the Ї key is filled. It keeps its
   width, whatever the number of fixes.
3. The menu bar icon is gray and shows no count while MovaSwitch is off, and Enabled is the
   first row of Settings.
4. While it is off, MovaSwitch does not listen to the keyboard.

## 0.0.2 - Not released

### Added

1. About, Settings and Check for Updates windows. About shows the version, commit and
   release date; Settings has Launch at Login, Enabled and both permissions.
2. A manual update check against GitHub releases. It can place the update command at an
   iTerm prompt, or offers to copy it; it never runs the command.
3. Correction history: **Record corrected words** is off by default, stays on this Mac
   and is removed with **Clear History…**.
4. The first launch of a new build opens the page of the first missing permission.

### Changed

1. New app icon and menu bar icon: an A / Ї switch with the number of fixes since launch.
2. The menu starts with About MovaSwitch and its version.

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
