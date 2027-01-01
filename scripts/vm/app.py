"""What the tests have to know about MovaSwitch: its names, its VM, and how it shows that macOS lets it work."""
import time

from auth import ask_person, forget_privacy, needs_person, show_question
from keyboard import Typing, words
from tartvm import Failed, VM


class App:
  name, bundle, process, cask = "MovaSwitch", "com.ihororlovskyi.mova-switch", "MovaSwitch", "mova-switch"
  # The clean VM and the image it is made from.
  template = "sonoma-base"
  image = "ghcr.io/cirruslabs/macos-sonoma-base@sha256:e2ebdfc4d354b336fe00d729c11a8136a019b8046f41cc183a2fe51b85d18f49"
  # The VM that `open` shows to a person.
  window_vm = VM
  # Addresses that must lead nowhere in the VM. The app calls only GitHub, for the update check.
  hosts = ()
  # What a user needs from the app, and the checks of scripts/test-vm.py that prove it.
  functions = {
    "a word typed in the wrong layout is fixed, both ways": ("words",),
    "the layout switches with the fix": ("layout",),
    "short words are fixed at once or with the next word": ("short-words",),
    "right words, digits and abbreviations stay": ("kept-words",),
    "Command-Z brings the text back and adds an exception": ("undo",),
    "Settings lists an exception and removes it": ("exceptions",),
    "nothing happens in a password field": ("password",),
    "an arrow, a click or another app cancels the fix": ("cancel",),
    "Enabled switch": ("enabled",),
    "count and total of corrections": ("counts",),
    "typed text is in no file and no log": ("private",),
    "recorded words and Clear History": ("history",),
    "Check for Updates": ("updates",),
    "fixes after a restart": ("restart",),
    "the first word after a login is fixed": ("first-word",),
  }
  # What no VM can show. A person checks it on a Mac, and no result here speaks about it.
  apart = ("a physical keyboard", "apps of other makers, such as terminals and editors")
  PERMISSIONS = ("Input Monitoring", "Accessibility")
  # Settings that the app writes by itself: another app of the shared VM may not count that as a change.
  own_settings = ("correctionTotal", "launchedBuilds")
  ALLOWED = "the app says Input Monitoring: allowed, Accessibility: allowed"

  def __init__(self, vm):
    self.vm = vm
    self.path = f"/Applications/{self.name}.app"

  def running(self):
    return self.vm.run(f"pgrep -x '{self.process}'", check=False).returncode == 0

  def open(self):
    if not self.running():
      self.vm.run(f"open '{self.path}'")
    self.vm.wait_for("the menu bar icon", lambda: self.vm.element(self.bundle, "AXMenuBarItem", ""), 30)

  def quit(self):
    if self.running():
      # Not through Apple Events: macOS would ask whether the guest agent may send them.
      self.vm.run(f"pkill -x '{self.process}'", check=False)
      self.vm.wait_for("the app quits", lambda: not self.running())

  def menu(self, item):
    self.vm.press(self.bundle, "AXMenuBarItem", "")
    self.vm.press(self.bundle, "AXMenuItem", item)

  def rows(self):
    self.vm.press(self.bundle, "AXMenuBarItem", "")
    self.vm.wait_element(self.bundle, "AXMenuItem", "Quit MovaSwitch", 10)
    rows = [item.get("title", "") for item in self.vm.elements(self.bundle) if item["role"] == "AXMenuItem"]
    self.vm.ui("key", 53)
    return rows

  def missing(self):
    self.open()
    rows = self.rows()
    return [name for name in self.PERMISSIONS if f"{name}: allowed" not in rows]

  def authorize(self):
    """What the app says about its permissions. Nothing here gives one."""
    if missing := self.missing():
      needs_person(self.name, missing)
    return self.ALLOWED

  def confirm(self):
    """The same where the permissions were there before, so a missing one is a failure."""
    if missing := self.missing():
      raise Failed(f"the app lost {' and '.join(missing)}")
    return self.ALLOWED

  def ask_person(self):
    for permission in self.PERMISSIONS:
      if permission in self.missing():
        # The app asks macOS for the first missing permission, which puts it into the list.
        self.menu("Open Privacy Settings...")
        ask_person(self.vm, self.name, permission)
      self.quit()
    # Whoever chose Cancel has not allowed the app, and that is no fault of the app.
    return self.authorize()

  def new_build(self):
    """The same for an update, which macOS can take for another app."""
    if self.missing():
      # The row of the old build would stand in the way of a person who allows the new one.
      self.quit()
      forget_privacy(self.vm, self.bundle)
    return self.authorize()

  def for_person(self):
    """In a window: the question about the first missing permission stays open. The menu of the app leads to the next one."""
    if missing := self.missing():
      self.quit()
      forget_privacy(self.vm, self.bundle)
      self.open()
      self.menu("Open Privacy Settings...")
      if not show_question(self.vm, self.name, missing[0]):
        raise Failed(f"macOS shows no question about {missing[0]}")
      needs_person(self.name, missing)
    return self.ALLOWED

  def equip(self):
    """What the shared VM needs once, before the app can work there."""
    typing = Typing(self.vm)
    return typing.prepare() + ", " + typing.dictionaries()

  def first_words(self, typing):
    """Right after a login the spelling service of macOS can be without the dictionary. The app then says that it fixes nothing, and
    goes on saying so until a few words are typed. Says how many words that took."""
    for count in range(6):
      self.open()
      if not any("spelling dictionary" in row for row in self.rows()):
        return f"; the app had no dictionary from macOS until {count} words were typed" if count else ""
      typing.word("ghbdsn ", "en")
      time.sleep(4)
    raise Failed("after 6 words the app still says that a spelling dictionary is missing")

  def smoke(self):
    typing = Typing(self.vm)
    typing.open()
    try:
      late = self.first_words(typing)
      text = words(typing) + late
      if late:
        # The app works by now, but a user has met words that stayed wrong.
        raise Failed(text)
      return text
    finally:
      self.vm.run("pkill -x TextEdit", check=False)

  def settings(self):
    self.open()
    if not self.vm.element(self.bundle, "AXCheckBox", "Launch at Login"):
      self.menu("Settings…")
    self.vm.wait_element(self.bundle, "AXCheckBox", "Launch at Login")

  def switch(self, name, on):
    """A checkbox of the Settings window."""
    self.settings()
    value = "1" if on else "0"
    if self.vm.wait_element(self.bundle, "AXCheckBox", name)["value"] != value:
      self.vm.press(self.bundle, "AXCheckBox", name)
    self.vm.wait_for(f"{name} is {value}", lambda: self.vm.element(self.bundle, "AXCheckBox", name)["value"] == value)

  def start_at_login(self):
    self.switch("Launch at Login", True)
