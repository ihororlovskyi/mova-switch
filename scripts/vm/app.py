"""What the tests have to know about MovaSwitch: its names, its VM, and how it shows that macOS lets it work."""
from auth import allow_privacy, forget_privacy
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
  }
  # What no VM can show. A person checks it on a Mac, and no result here speaks about it.
  apart = ("a physical keyboard", "apps of other makers, such as terminals and editors")
  PERMISSIONS = ("Input Monitoring", "Accessibility")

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

  def authorize(self):
    """Gives the app what it needs and returns what the app says about it."""
    for permission in self.PERMISSIONS:
      self.open()
      if f"{permission}: not allowed" in self.rows():
        # The app asks macOS for the first missing permission, which puts it into the list.
        self.menu("Open Privacy Settings...")
      allow_privacy(self.vm, self.name, permission)
      self.quit()
    return self.confirm()

  def new_build(self):
    """The same for an update, which macOS can take for another app."""
    self.open()
    rows = self.rows()
    lost = [name for name in self.PERMISSIONS if f"{name}: not allowed" in rows]
    if not lost:
      return "the new build kept the permissions. " + self.confirm()
    self.quit()
    forget_privacy(self.vm, self.bundle)
    return f"macOS dropped {' and '.join(lost)} for the new build. " + self.authorize()

  def confirm(self):
    """What the app says about its permissions, without giving anything again."""
    self.open()
    rows = self.rows()
    missing = [name for name in self.PERMISSIONS if f"{name}: allowed" not in rows]
    if missing:
      raise Failed(f"the app has no {' and no '.join(missing)}: {rows}")
    return "the app says Input Monitoring: allowed, Accessibility: allowed"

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
