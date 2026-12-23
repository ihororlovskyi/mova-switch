# mova-switch

A tiny macOS menu bar app that fixes words typed in the wrong keyboard layout,
English <-> Ukrainian. Type `ghbdsn` with the English layout on and press Space:
MovaSwitch replaces it with `привіт` and switches the input source to Ukrainian.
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
   the other language, MovaSwitch deletes the word with synthetic Backspace
   presses, types the corrected word and switches the layout.
4. Some short words read as a word in both layouts: `wt` (`це`) is in the English
   dictionary. The common unambiguous ones are fixed at once. Single letters and
   words such as `db` (`ви`) wait for the next word and are fixed together with it:
   `f wt` becomes `а це`.
5. Words with digits, camelCase and short all-caps words (abbreviations) are left
   alone. So is a word whose beginning the app did not see: after an arrow key, a
   held key, the number pad or Backspace into earlier text it waits for the next
   word. Switching to another app drops everything collected, and so does switching
   the layout in the middle of a word.
6. When you are already typing the next word before a fix is ready, both are fixed
   together. A click, an arrow key or Backspace in between cancels the fix.
7. Nothing happens while macOS Secure Input is on (password fields). It and a pause of
   10 seconds drop everything collected.
8. Fixes stay off until both the English and the Ukrainian spelling dictionaries are
   on the Mac; the menu names the missing one. macOS downloads the dictionary after
   the language is added in System Settings > Keyboard > Text Input > Edit > Spelling.

## Privacy

MovaSwitch sees every key press, so it is built to forget them: the current word
lives only in memory until the next Space (a short ambiguous word until the word
after it is judged), nothing is written to disk or logs,
and the app makes no network requests.

## Install

### Homebrew (recommended)

```sh
brew tap ihororlovskyi/tap
brew trust --cask ihororlovskyi/tap/mova-switch
brew install --cask ihororlovskyi/tap/mova-switch
```

The app is ad-hoc signed and not notarized. If macOS blocks the first launch, open
System Settings > Privacy & Security and choose **Open Anyway**. Then allow the app as
described in [Permissions](#permissions). If you installed MovaSwitch from a clone, run
`./install.sh uninstall` first.

Update and remove it with Homebrew too:

```sh
brew upgrade --cask mova-switch
brew uninstall --cask mova-switch
```

After an update allow the app again: see [Permissions](#permissions).

### From a clone

```sh
git clone https://github.com/ihororlovskyi/mova-switch.git
cd mova-switch
./install.sh
```

It needs Xcode 16 and XcodeGen (`brew install xcodegen`). Then allow the app as described
in [Permissions](#permissions).

### Update a clone

```sh
./install.sh update
```

It pulls the current branch and reinstalls the app only when the build has changed.

### Uninstall a clone

```sh
./install.sh uninstall
```

This also removes the settings and the permissions.

## Build

Requires Xcode 16 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
scripts/test.sh       # detector unit tests
scripts/build-app.sh  # ad-hoc signed build/MovaSwitch.app
```

## Permissions

MovaSwitch needs two permissions in System Settings > Privacy & Security:

1. **Input Monitoring** - to see key presses.
2. **Accessibility** - to type the corrected word.

Open the app (Finder or `open build/MovaSwitch.app`), click the keyboard icon in
the menu bar, choose **Open Privacy Settings...**, switch MovaSwitch on in both
lists, then quit and reopen it. The menu shows the state of each permission.

The build is ad-hoc signed, so macOS ties the permission to this exact build.
`install.sh` resets the permissions when it installs a changed build, so allow the app
again after an update. After a Homebrew update, or for a build you opened by hand, remove MovaSwitch from both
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
5. After a click in the middle of a word, the part typed after the click is judged
   as a word of its own. A focus change inside one app without a click or a key
   press is not noticed.
6. An English word with `:` typed in Ukrainian (`руддщЖ`) looks like mixed case and
   stays.
7. MovaSwitch deletes as many characters as you typed. If macOS autocorrection or a
   text replacement changes the word on the same Space, the fix can take a neighbouring
   character: turn off **Correct spelling automatically** in System Settings > Keyboard.
8. Apps that read the key code instead of the Unicode string of a synthetic
   event may receive wrong characters.

## License

[MIT](LICENSE)
