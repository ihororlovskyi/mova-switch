# mova-switch

A tiny macOS menu bar app that fixes words typed in the wrong keyboard layout,
English <-> Ukrainian. Type `ghbdsn` with the English layout on and press Space:
mova-switch replaces it with `привіт` and switches the input source to Ukrainian.
Type `руддщ` in Ukrainian and you get `hello`.

Status: prototype 0.0.1. Apple Silicon, macOS 14 or later.

## How it works

1. A listen-only keyboard event tap collects the keys of the current word in
   memory. Space ends the word; Return, Tab, arrows, shortcuts with Command,
   Control or Option, and mouse clicks drop it.
2. The detector renders the same keys through both enabled layouts (the live
   layout tables come from `UCKeyTranslate`, so Ukrainian and Ukrainian-PC both
   work, including х ї ж є б ю ґ and the apostrophe on punctuation keys).
3. If the word as typed is in the macOS spell-checker dictionary of the current
   language, it stays. Otherwise, if the other rendering is a dictionary word of
   the other language, mova-switch deletes the word with synthetic Backspace
   presses, types the corrected word and switches the layout.
4. Some short words read as a word in both layouts: `wt` (`це`) is in the English
   dictionary. The common unambiguous ones are fixed at once. Single letters and
   words such as `db` (`ви`) wait for the next word and are fixed together with it:
   `f wt` becomes `а це`.
5. Words with digits, camelCase and short all-caps words (abbreviations) are left
   alone. Nothing happens while macOS Secure Input is
   on (password fields).

## Privacy

mova-switch sees every key press, so it is built to forget them: the current word
lives only in memory until the next Space (a short ambiguous word until the word
after it is judged), nothing is written to disk or logs,
and the app makes no network requests.

## Install

The repository is private and has no releases yet, so the script builds the app from
a clone:

```sh
git clone git@github.com:ihororlovskyi/mova-switch.git
cd mova-switch
./install.sh
```

It needs Xcode 16 and XcodeGen (`brew install xcodegen`). Then allow the app as described
in [Permissions](#permissions).

## Update

```sh
./install.sh update
```

It pulls the current branch and reinstalls the app only when the build has changed.

## Uninstall

```sh
./install.sh uninstall
```

This also removes the settings and the permissions.

## Build

Requires Xcode 16 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
scripts/test.sh       # detector unit tests
scripts/build-app.sh  # ad-hoc signed build/mova-switch.app
```

## Permissions

mova-switch needs two permissions in System Settings > Privacy & Security:

1. **Input Monitoring** - to see key presses.
2. **Accessibility** - to type the corrected word.

Open the app (Finder or `open build/mova-switch.app`), click the keyboard icon in
the menu bar, choose **Open Privacy Settings...**, switch mova-switch on in both
lists, then quit and reopen it. The menu shows the state of each permission.

The build is ad-hoc signed, so macOS ties the permission to this exact build.
`install.sh` resets the permissions when it installs a changed build, so allow the app
again after an update. For a build you opened by hand, remove mova-switch from both
lists with the minus button and add it again, or reset it:

```sh
tccutil reset ListenEvent com.ihororlovskyi.mova-switch
tccutil reset PostEvent com.ihororlovskyi.mova-switch
tccutil reset Accessibility com.ihororlovskyi.mova-switch
```

## Known limits

1. Only the first enabled English and the first enabled Ukrainian layout are
   used as a pair.
2. Correction happens on Space only. There is no undo shortcut yet: use the
   app's own Undo or retype.
3. A word that is valid in both languages stays as typed unless it is on the
   built-in list of short words. A single letter with no wrong-layout word right
   after it stays too.
4. Keys typed while the correction is being posted may land in between.
5. Apps that read the key code instead of the Unicode string of a synthetic
   event may receive wrong characters.

## License

[MIT](LICENSE)
