"""Types into TextEdit of the guest with the keys of a physical keyboard, so that MovaSwitch has something to fix."""
import time

from tartvm import Failed, GUEST_DIR, Skipped

# Key codes of a US keyboard by the character they carry, those the words below need.
CODES = {"b": 11, "c": 8, "d": 2, "e": 14, "f": 3, "g": 5, "h": 4, "l": 37, "m": 46, "n": 45, "o": 31, "p": 35, "r": 15,
         "s": 1, "t": 17, "w": 13, "1": 18, " ": 49}
RETURN, LEFT, RIGHT, DOWN, KEY_Z = 36, 123, 124, 125, 6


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


def words(typing):
  typing.word("ghbdsn ", "en")
  typing.becomes("привіт ")
  typing.word("hello ", "uk")
  typing.becomes("hello ")
  return "ghbdsn becomes привіт, руддщ becomes hello"
