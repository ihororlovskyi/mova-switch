# mova-switch

A tiny macOS menu bar app that fixes words typed in the wrong keyboard layout,
English <-> Ukrainian. Type `ghbdsn` with the English layout on and press Space:
MovaSwitch replaces it with `привіт` and switches the input source to Ukrainian.
Type `руддщ` in Ukrainian and you get `hello`.

Status: prototype 0.0.4. Apple Silicon, macOS 14 or later.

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

## Undo a fix

Press Cmd-Z right after a fix: the text comes back as you typed it, with the layout, and the
word that caused the fix becomes an exception, so it is not fixed again. When several words
were fixed together, all of them come back and only the last one becomes an exception. Case
and the punctuation around the word do not matter.

This works until the next key press, click, app or layout change, for 10 seconds at most.
Only then does MovaSwitch take Cmd-Z; at any other time the shortcut goes to the app in front.
**Settings… > Exceptions** lists the words and removes them. When an exception could not be
saved, or the undone fix could not be removed from the correction history, Settings says so
until MovaSwitch quits.

## Menu bar and windows

The menu bar icon shows the A and Ї keys, and the key of the current layout is filled, also
after you switch the layout yourself. With a layout of another language neither is. The number
of fixes since launch is in the corner (`99+` from 100); while it is zero, an arrow takes its
place. While the app is off, the icon is gray, without the count, and MovaSwitch does not
listen to the keyboard. The menu shows the exact number, the total of all sessions, the
Enabled toggle and the state of both permissions, and opens:

1. **Settings…** - Enabled, Launch at Login, the correction history, the exceptions and the
   permissions.
2. **Check for Updates…** - compares this copy with the latest GitHub release.
3. **About MovaSwitch** - version, commit, release date and links.

The total leaves out the fixes you undid. Versions before 0.0.4 did not keep it, so it starts
from the fixes in the correction history, if any. **Clear History…** does not change it.

## Privacy

MovaSwitch sees every key press, so it is built to forget them: the current word
lives only in memory until the next Space (a short ambiguous word until the word
after it is judged, a fixed one for up to 10 seconds so it can be undone), and typed text is
not logged.

A word whose fix you undid is saved in lower case, without the punctuation around it
or a time, in `exceptions.txt` in the folder below (readable by your user only) until you
remove it in Settings. This is the only typed text saved by default. The total of fixes is
saved as a number.

**Record corrected words** in Settings is off by default. When you switch it on, the
corrected text of each fix and its time are saved on this Mac only, in
`~/Library/Application Support/com.ihororlovskyi.mova-switch/corrections.jsonl`
(readable by your user, the last 1000 fixes). It may contain anything you type.
**Clear History…** deletes the file.

A write that was cut off can leave a second copy of either file beside it, with `.new` at the
end of its name. **Clear History…** and **Clear Exceptions…** delete that copy too.

The only network request is the update check: it asks GitHub for the latest release
when you choose **Check for Updates…** or click **Check Again** in its window.
Nothing about your typing is sent.

## Install

```sh
brew tap ihororlovskyi/tap
brew trust --cask ihororlovskyi/tap/mova-switch
brew install --cask ihororlovskyi/tap/mova-switch
```

The app is ad-hoc signed and not notarized. If macOS blocks the first launch, open
System Settings > Privacy & Security and choose **Open Anyway**. Then allow the app as
described in [Permissions](#permissions). If you installed MovaSwitch from a clone, run
`./install.sh uninstall` first.

<details>
<summary>Update</summary>

```sh
brew update && brew upgrade --cask mova-switch
```

After an update allow the app again: see [Permissions](#permissions).

</details>

<details>
<summary>Uninstall</summary>

```sh
brew uninstall --cask mova-switch
```

The settings stay in `~/Library/Preferences/com.ihororlovskyi.mova-switch.plist` and the
recorded words and exceptions, if any, in the folder named in [Privacy](#privacy): delete them
by hand, or use **Clear History…** and **Clear Exceptions…** before you uninstall.

</details>

### From a clone

```sh
git clone https://github.com/ihororlovskyi/mova-switch.git
cd mova-switch
./install.sh
```

It needs Xcode 16 and XcodeGen (`brew install xcodegen`). Then allow the app as described
in [Permissions](#permissions).

<details>
<summary>Update a clone</summary>

```sh
./install.sh update
```

It pulls the current branch and reinstalls the app only when the build has changed.

</details>

<details>
<summary>Uninstall a clone</summary>

```sh
./install.sh uninstall
```

This also removes the settings, the recorded words, the exceptions and the permissions.

</details>

## Build

Requires Xcode 16 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
scripts/test.sh        # unit tests of the detector, updates, history, exceptions and views
scripts/build-app.sh   # ad-hoc signed build/MovaSwitch.app
scripts/build-rc.sh 1  # release candidate of a clean commit in build/rc/
scripts/check-rc.sh    # types into its own window to check the app in /Applications
scripts/vm-test.sh run         # installs, allows, updates and removes the app in a disposable macOS VM
scripts/vm-test.sh functional  # types into real apps of such a VM and checks the fixes
```

The last two need [Tart](https://tart.run) and leave your Mac alone:
[scripts/vm/README.md](scripts/vm/README.md) has the setup and the meaning of the results.

Candidates are signed with the maintainer's own certificate, so that macOS keeps the
permissions from one candidate to the next. To build one yourself, set
`MOVASWITCH_SIGN_IDENTITY` to your code signing certificate, or to `-` for an ad-hoc
signature. The same variable works for `build-app.sh` and `install.sh`.

## Permissions

MovaSwitch needs two permissions in System Settings > Privacy & Security:

1. **Input Monitoring** - to see key presses.
2. **Accessibility** - to type the corrected word.

The first launch of a new build opens the page of the first missing permission. For the
next one, click the A / Ї icon in the menu bar and choose **Open Privacy Settings...**. Switch
MovaSwitch on in both lists, then quit and reopen it. The menu and Settings show the
state of each permission.

Releases are ad-hoc signed, so macOS ties the permission to this exact build.
`install.sh` resets the permissions when it installs a build with another signature, so
allow the app again after an update. After a Homebrew update, or for a build you opened by hand, remove MovaSwitch from both
lists with the minus button and add it again, or reset it:

```sh
tccutil reset ListenEvent com.ihororlovskyi.mova-switch
tccutil reset PostEvent com.ihororlovskyi.mova-switch
tccutil reset Accessibility com.ihororlovskyi.mova-switch
```

## Known limits

1. Only the first enabled English and the first enabled Ukrainian layout are
   used as a pair.
2. Correction happens on Space only. Once you type on, Cmd-Z no longer undoes the fix:
   use the app's own Undo or retype.
3. A word that is valid in both languages stays as typed unless it is on the
   built-in list of short words. A single letter with no wrong-layout word right
   after it stays too.
4. Keys typed while the correction is being posted may land in between.
5. After a click in the middle of a word, the part typed after the click is judged
   as a word of its own, and so is the part typed after MovaSwitch was switched on.
   A focus change inside one app without a click or a key press is not noticed.
6. An English word with `:` typed in Ukrainian (`руддщЖ`) looks like mixed case and
   stays.
7. MovaSwitch deletes as many characters as you typed. If macOS autocorrection or a
   text replacement changes the word on the same Space, the fix can take a neighbouring
   character: turn off **Correct spelling automatically** in System Settings > Keyboard.
8. Apps that read the key code instead of the Unicode string of a synthetic
   event may receive wrong characters.

## License

[MIT](LICENSE)
