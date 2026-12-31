#!/usr/bin/env python3
"""Tests what MovaSwitch does, in a disposable macOS VM: types with key codes into real apps of the guest.

  scripts/test-vm.py [--candidate WHAT] [--template NAME]

WHAT is a commit, a MovaSwitch.app or its ZIP; without it the last commit is built. Usually started by
`scripts/vm-test.sh functional`, which judges the report. Results go to build/vm/<time>-functional. Exit code: 0
everything passed, 1 a check failed, 2 nothing was started, 3 nothing failed but some checks could not run.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent / "vm"))
from tartvm import Failed, GUEST_DIR, Refused, Skipped  # noqa: E402
import vmtest  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
DATA = "Library/Application Support/com.ihororlovskyi.mova-switch"
# Key codes of a US keyboard by the character they carry, those the words below need.
CODES = {"b": 11, "c": 8, "d": 2, "e": 14, "f": 3, "g": 5, "h": 4, "l": 37, "m": 46, "n": 45, "o": 31, "p": 35, "r": 15,
         "s": 1, "t": 17, "w": 13, "1": 18, " ": 49}
RETURN, LEFT, RIGHT, DOWN, KEY_Z = 36, 123, 124, 125, 6
# Looks for the words in every file of the app, and in every other file of the user that changed since the given time: the
# app could write anywhere. TextEdit holds the text itself, and the agent of Tart writes down the commands of this test, words
# included. The words are looked for as text and as a binary property list has them.
SEARCH = '''import json, os, sys
since, tops, words = float(sys.argv[1]), sys.argv[2].split(":"), sys.argv[3:]
own, others, found, closed = 0, 0, [], []
for top in tops:
  for folder, folders, names in os.walk(top):
    folders[:] = [name for name in folders if "TextEdit" not in name and name != "vm-test"]
    for name in names:
      path = os.path.join(folder, name)
      mine = "com.ihororlovskyi.mova-switch" in path or "MovaSwitch" in path
      if "TextEdit" in name or name == "tart-guest-agent.log" or not os.path.isfile(path) or os.path.islink(path):
        continue
      try:
        if not mine and os.stat(path).st_mtime < since:
          continue
        data = open(path, "rb").read()
      except OSError:
        if mine:
          closed.append(path)
        continue
      own, others = own + mine, others + (not mine)
      if any(word.encode(code) in data for word in words for code in ("utf-8", "utf-16-be", "utf-16-le")):
        found.append(path)
print(json.dumps({"own": own, "others": others, "found": found, "closed": closed}))
'''


class Typing:
  """TextEdit with one plain text. A word is always the last line, so nothing has to be deleted before the next one."""

  def __init__(self, vm):
    self.vm = vm

  def prepare(self):
    self.tool("enable", "en", "uk")
    # macOS must not correct what is typed: only MovaSwitch may.
    for name in ("NSAutomaticSpellingCorrectionEnabled", "NSAutomaticCapitalizationEnabled",
                 "NSAutomaticPeriodSubstitutionEnabled", "NSAutomaticTextCompletionEnabled", "WebAutomaticSpellingCorrectionEnabled"):
      self.vm.run(f"defaults write -g {name} -bool false")
    self.vm.run("defaults write com.apple.TextEdit RichText -bool false; "
                "defaults write com.apple.TextEdit CorrectSpellingAutomatically -bool false")
    return "layouts for en and uk, TextEdit without corrections of its own"

  def dictionaries(self):
    """A clean image has only the English dictionary. macOS loads one from Apple for every language in the list of the user."""
    spells = lambda: self.vm.run(f"{GUEST_DIR}/typing spells en uk", check=False).returncode == 0
    if spells():
      return "en and uk were there"
    self.vm.run("defaults write -g AppleLanguages -array en-US uk-UA")
    self.tool("layout", "uk")
    try:
      self.vm.wait_for("the Ukrainian dictionary", spells, 300)
    except Failed:
      raise Skipped("macOS did not load the Ukrainian spelling dictionary in 5 minutes, and without it the app fixes nothing")
    return "macOS loaded the Ukrainian one after Ukrainian was added to the languages"

  def tool(self, *arguments):
    return self.vm.run(f"{GUEST_DIR}/typing " + " ".join(map(str, arguments))).text

  def open(self):
    self.vm.run(f"open -a TextEdit '{self.vm.write('typing.txt', '')}'")
    self.vm.wait_element("TextEdit", "AXTextArea", "")
    self.vm.ui("click", "TextEdit", "AXTextArea", "")
    # After a restart macOS brings the old text back, and the click can land in the middle of it.
    self.vm.ui("key", DOWN, "command")

  def layout(self):
    return self.tool("layout")

  def keys(self, text):
    """The keys that carry these characters on a US keyboard, whatever the layout is."""
    self.tool("keys", *(("'^'" if key.isupper() else "") + str(CODES[key.lower()]) for key in text))

  def begin(self, language):
    self.vm.run("open -a TextEdit")
    self.tool("layout", language)
    self.vm.ui("key", RETURN)
    time.sleep(0.5)

  def word(self, text, language):
    self.begin(language)
    self.keys(text)

  def line(self):
    return self.vm.element("TextEdit", "AXTextArea", "").get("value", "").split("\n")[-1]

  def becomes(self, expected):
    try:
      self.vm.wait_for("the text", lambda: self.line() == expected, 8)
    except Failed:
      raise Failed(f"the text is {self.line()!r}, not {expected!r}")

  def stays(self, expected):
    """Long enough for a fix to come: the app does one in less than a second."""
    time.sleep(2)
    if self.line() != expected:
      raise Failed(f"the text became {self.line()!r}, not {expected!r}")


def number(rows, title):
  return next((int(row.removeprefix(title)) for row in rows if row.startswith(title)), -1)


def counts(app):
  rows = app.rows()
  return number(rows, "Corrections this session: "), number(rows, "Corrections total: ")


def ready(app):
  rows = app.confirm() and app.rows()
  if missing := [row for row in rows if "spelling dictionary" in row]:
    raise Failed(f"macOS has both dictionaries, but the app says {missing}")
  return "both permissions and both dictionaries are there"


def words(typing):
  typing.word("ghbdsn ", "en")
  typing.becomes("привіт ")
  typing.word("hello ", "uk")
  typing.becomes("hello ")
  return "ghbdsn becomes привіт, руддщ becomes hello"


def layout(typing):
  for text, before, after in (("ghbdsn ", "en", "uk"), ("hello ", "uk", "en")):
    typing.word(text, before)
    typing.vm.wait_for(f"the layout {after}", lambda: typing.layout() == after, 8)
  return "en to uk and uk to en"


def short_words(typing):
  typing.word("wt ", "en")
  typing.becomes("це ")
  typing.word("f ", "en")
  typing.stays("f ")
  typing.keys("wt ")
  typing.becomes("а це ")
  typing.word("db ", "en")
  typing.stays("db ")
  typing.keys("ghbdsn ")
  typing.becomes("ви привіт ")
  return "wt at once, f and db with the next word"


def kept_words(typing, app):
  before = counts(app)
  for text, language, shown in (("hello ", "en", "hello "), ("ghbdsn ", "uk", "привіт "), ("ghbdsn1 ", "en", "ghbdsn1 "),
                                ("PCE ", "en", "PCE "), ("npm ", "en", "npm ")):
    typing.word(text, language)
    typing.stays(shown)
  if counts(app) != before:
    raise Failed(f"the counts changed from {before} to {counts(app)}")
  return "hello, привіт, ghbdsn1, PCE and npm"


def exception_file(vm):
  return vm.run(f"cat ~/'{DATA}/exceptions.txt'", check=False).stdout.decode().split()


def undo(typing, app):
  session, total = counts(app)
  typing.word("world ", "uk")
  typing.becomes("world ")
  typing.vm.ui("key", KEY_Z, "command")
  typing.becomes("цщкдв ")
  typing.vm.wait_for("the layout uk", lambda: typing.layout() == "uk", 8)
  if counts(app) != (session, total):
    raise Failed(f"the undone fix is counted: {counts(app)} after {(session, total)}")
  if exception_file(typing.vm) != ["цщкдв"]:
    raise Failed(f"exceptions.txt holds {exception_file(typing.vm)}")
  typing.word("world ", "uk")
  typing.stays("цщкдв ")
  return "text, layout and counts are back, the word is not fixed again"


def exceptions(typing, app):
  vm = typing.vm
  app.settings()
  vm.wait_element(app.bundle, "AXStaticText", "цщкдв")
  vm.ui("click", app.bundle, "AXStaticText", "цщкдв")
  vm.wait_for("Remove can be pressed", lambda: vm.element(app.bundle, "AXButton", "Remove").get("enabled") == "1")
  vm.press(app.bundle, "AXButton", "Remove")
  vm.wait_for("the word leaves the list", lambda: not vm.element(app.bundle, "AXStaticText", "цщкдв"))
  if exception_file(vm):
    raise Failed(f"exceptions.txt still holds {exception_file(vm)}")
  typing.word("world ", "uk")
  typing.becomes("world ")
  return "the word is in the list, and fixed again after Remove"


def ask(typing, hidden):
  """Types a word into a dialog of macOS and returns what the dialog got."""
  vm = typing.vm
  typing.tool("layout", "en")
  dialog = vm.background("osascript -e 'display dialog \"MovaSwitch test\" default answer \"\"" +
                         (" with hidden answer" if hidden else "") + " giving up after 60'")
  try:
    vm.wait_element("osascript", "AXTextField", "")
    vm.ui("click", "osascript", "AXTextField", "")
    time.sleep(1)
    typing.keys("ghbdsn ")
    time.sleep(2)
    vm.press("osascript", "AXButton", "OK")
    text = dialog.communicate(timeout=30)[0].decode()
  finally:
    dialog.kill()
    vm.run("pkill -x osascript", check=False)
  return text.partition("text returned:")[2].partition(", gave up:")[0].rstrip("\n")


def password(typing, app):
  before = counts(app)
  shown = ask(typing, hidden=False)
  if shown != "привіт ":
    raise Failed(f"the same dialog with a plain field got {shown!r}, so it proves nothing")
  hidden = ask(typing, hidden=True)
  if hidden != "ghbdsn ":
    raise Failed(f"the password field got {hidden!r}")
  if counts(app) != (before[0] + 1, before[1] + 1):
    raise Failed(f"the counts went from {before} to {counts(app)}, not up by the one fix of the plain field")
  return "a plain field gets привіт, a password field of the same dialog keeps ghbdsn"


def cancel(typing):
  vm = typing.vm

  def arrows():
    vm.ui("key", LEFT)
    vm.ui("key", RIGHT)

  def click():
    # Below the last line the caret goes to the end of the text.
    box = vm.element("TextEdit", "AXTextArea", "")
    vm.ui("click", box["x"] + box["w"] // 2, box["y"] + box["h"] - 8)

  def other_app():
    vm.run("open -a Finder")
    time.sleep(1.5)
    vm.run("open -a TextEdit")
    time.sleep(1.5)

  for name, act in (("an arrow", arrows), ("a click", click), ("another app", other_app)):
    typing.word("ghbdsn", "en")
    act()
    typing.keys(" ")
    try:
      typing.stays("ghbdsn ")
    except Failed as reason:
      raise Failed(f"after {name}: {reason}")
  return "after each of them the word stays"


def enabled(typing, app):
  icon = lambda: typing.vm.element(app.bundle, "AXMenuBarItem", "").get("label", "")
  app.menu("Enabled")
  typing.vm.wait_for("the icon says off", lambda: icon().startswith("MovaSwitch, off"))
  typing.word("ghbdsn ", "en")
  typing.stays("ghbdsn ")
  app.menu("Enabled")
  typing.vm.wait_for("the icon says on", lambda: icon() and not icon().startswith("MovaSwitch, off"))
  typing.word("ghbdsn ", "en")
  typing.becomes("привіт ")
  return "off: nothing is fixed and the icon says so; on: fixed again"


def count_fixes(typing, app):
  session, total = counts(app)
  if session < 1 or total < session:
    raise Failed(f"session {session}, total {total}")
  words(typing)
  if counts(app) != (session + 2, total + 2):
    raise Failed(f"two fixes moved the counts from {(session, total)} to {counts(app)}")
  return f"session {session} to {session + 2}, total {total} to {total + 2}"


def search(vm, since, *texts):
  script = vm.write("search.py", SEARCH)
  tops = '"$HOME:$TMPDIR:/private/tmp:/Library/Logs:/Users/Shared"'
  result = json.loads(vm.run(f"/usr/bin/python3 {script} {since} {tops} " + " ".join(texts), timeout=180).stdout)
  if result["closed"]:
    raise Failed(f"files of the app that nobody can read: {result['closed']}")
  return result


def private(typing, app):
  since = typing.vm.run("date +%s").text
  words(typing)
  # Until macOS writes the preferences of the app there may be a moment.
  time.sleep(2)
  result = search(typing.vm, since, "привіт", "ghbdsn", "руддщ")
  if not result["own"]:
    raise Failed("the search saw no file of the app")
  if result["found"]:
    raise Failed(f"typed text is in {result['found']}")
  log = typing.vm.run("/usr/bin/log show --last 15m --info --debug --predicate 'process == \"MovaSwitch\"'", timeout=180).stdout.decode()
  if len(log.splitlines()) < 2:
    raise Failed("the log has no line of the app, so it proves nothing")
  if any(word in log for word in ("привіт", "ghbdsn", "руддщ")):
    raise Failed("typed text is in the log")
  return (f"{result['own']} files of the app, {result['others']} other files changed meanwhile, "
          f"{len(log.splitlines())} lines of the log")


def history(typing, app):
  vm = typing.vm
  app.switch("Record corrected words", True)
  words(typing)
  file = f"~/'{DATA}/corrections.jsonl'"
  vm.wait_for("two recorded words", lambda: len(vm.run(f"cat {file}", check=False).stdout.splitlines()) == 2)
  text = vm.run(f"cat {file}").stdout.decode()
  if "привіт" not in text or "hello" not in text:
    raise Failed(f"the history holds {text!r}")
  # The search of the check before finds a word that is there.
  if not search(vm, 0, "привіт")["found"]:
    raise Failed("the search for typed text does not find the history")
  if vm.run(f"stat -f %Lp {file}").text != "600":
    raise Failed("other users can read the history")
  total = counts(app)[1]
  app.settings()
  vm.press(app.bundle, "AXButton", "Clear History…")
  vm.press(app.bundle, "AXButton", "Clear History")
  vm.wait_for("the file is gone", lambda: vm.run(f"test -e {file}", check=False).returncode == 1)
  app.switch("Record corrected words", False)
  if counts(app)[1] != total:
    raise Failed(f"Clear History changed the total from {total} to {counts(app)[1]}")
  return "two words recorded, readable by the user only, then cleared; the total stays"


def updates(app):
  vm = app.vm
  address = vm.run("curl -fsS -o /dev/null -w '%{redirect_url}' https://github.com/ihororlovskyi/mova-switch/releases/latest").text
  tag = address.rsplit("/", 1)[1].lstrip("v")
  latest = [int(part) for part in tag.split(".")]
  info = vmtest.app_info(vm, app)
  own = [int(part) for part in info["CFBundleShortVersionString"].split(".")]
  # A release candidate is older than the release of the same number.
  expected = (f"MovaSwitch v{tag} is ready to install." if own < latest or (own == latest and "AppPrerelease" in info)
              else "This version is newer than the latest stable release." if own > latest else "MovaSwitch is up to date.")
  app.menu("Check for Updates…")

  def answer():
    texts = [item.get("value", "") for item in vm.elements(app.bundle) if item["role"] == "AXStaticText"]
    if any("limiting requests" in text for text in texts):
      raise Skipped("GitHub limits the requests of this network")
    return next((text for text in texts if text == expected), None)

  return vm.wait_for(f"the answer {expected}", answer, 30)


def restart(typing, app):
  total = counts(app)[1]
  text = vmtest.restart(typing.vm, app)
  if counts(app) != (0, total):
    raise Failed(f"the counts are {counts(app)}, not {(0, total)}")
  typing.open()
  words(typing)
  return text + "; the total stays, words are fixed"


def build(commit, work):
  """The app of a commit, ad-hoc signed, from a private copy, so edits made meanwhile cannot get in."""
  source = work / "source"
  known = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--verify", "--quiet", commit + "^{commit}"], capture_output=True)
  if known.returncode:
    raise Refused(f"{commit} is no commit, no .app and no ZIP")
  sha = known.stdout.decode().strip()
  print(f"Building {sha[:7]}", flush=True)
  for command in (["git", "clone", "--quiet", "--no-checkout", str(ROOT), str(source)],
                  ["git", "-C", str(source), "checkout", "--quiet", "--detach", sha],
                  [str(source / "scripts/build-app.sh"), str(work / "MovaSwitch.app")]):
    environment = {name: value for name, value in os.environ.items() if not name.startswith("MOVASWITCH_")}
    result = subprocess.run(command, capture_output=True, env=environment)
    if result.returncode:
      raise Refused(f"{' '.join(command)}\n{(result.stdout + result.stderr).decode(errors='replace')[-2000:]}")
  return work / "MovaSwitch.app"


def test(report, vm, app, archive):
  typing = Typing(vm)
  report.check("install", "the candidate", lambda: vmtest.install_candidate(vm, app, archive))
  report.check("typing", "keyboard layouts and TextEdit", lambda: typing.prepare(), ["install"])
  report.check("dictionaries", "spelling dictionaries of macOS", typing.dictionaries, ["typing"])
  report.check("authorize", vmtest.WORKS, app.new_build, ["typing"])
  report.check("ready", "the app can fix words", lambda: (ready(app), typing.open())[0], ["dictionaries", "authorize"])
  for name, title, body in (
    ("words", "words in the wrong layout, both ways", lambda: words(typing)),
    ("layout", "the layout switches with the fix", lambda: layout(typing)),
    ("short-words", "short words", lambda: short_words(typing)),
    ("kept-words", "right words, digits, abbreviations", lambda: kept_words(typing, app)),
    ("undo", "Command-Z after a fix", lambda: undo(typing, app)),
  ):
    report.check(name, title, body, ["ready"])
  report.check("exceptions", "the list of exceptions in Settings", lambda: exceptions(typing, app), ["undo"])
  for name, title, body in (
    ("password", "a password field", lambda: password(typing, app)),
    ("cancel", "an arrow, a click, another app", lambda: cancel(typing)),
    ("enabled", "Enabled switch", lambda: enabled(typing, app)),
    ("counts", "count and total", lambda: count_fixes(typing, app)),
    ("private", "no typed text in files and in the log", lambda: private(typing, app)),
    ("history", "recorded words", lambda: history(typing, app)),
    ("restart", "after a restart of macOS", lambda: restart(typing, app)),
  ):
    report.check(name, title, body, ["ready"])
  report.check("updates", "Check for Updates", lambda: updates(app), ["install"])


def main():
  parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
  parser.add_argument("--candidate", default="HEAD", metavar="WHAT", help="a commit, an .app or its ZIP")
  parser.add_argument("--template", default=vmtest.App.template, metavar="NAME", help="the clean VM, only ever cloned")
  args = parser.parse_args()
  args.wait = 0
  signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
  output = ROOT / "build/vm" / time.strftime("%Y%m%d-%H%M%S-functional")
  output.mkdir(parents=True)
  work = Path(tempfile.mkdtemp(prefix="vmtest."))
  try:
    # A person allowed the app there. macOS keeps that for the same build and for builds signed with the same certificate.
    ready = args.template == vmtest.App.template and vmtest.READY in vmtest.machines()
    args.profile = "ready" if ready else "clean"
    vmtest.check_host(vmtest.READY if ready else args.template)
    if Path(args.candidate).suffix not in (".app", ".zip"):
      args.candidate = build(args.candidate, work)
    vm, app, report, archive, template = vmtest.start(args, output, work)
    with vmtest.disposable(vm, report, template):
      test(report, vm, app, archive)
    return vmtest.finish(report, output)
  except Refused as reason:
    print(f"Not started: {reason}", file=sys.stderr)
    if not any(output.iterdir()):
      output.rmdir()
    return 2
  finally:
    shutil.rmtree(work, ignore_errors=True)
    shutil.rmtree(output / ".tools", ignore_errors=True)


if __name__ == "__main__":
  sys.exit(main())
