// Presses the keys of a physical keyboard in the guest and switches its layout. `ui type` sends characters, which
// tells the app nothing about the layout they were typed in.
import AppKit
import Carbon

func fail(_ text: String) -> Never {
  FileHandle.standardError.write(Data((text + "\n").utf8))
  exit(1)
}

func language(_ source: TISInputSource) -> String {
  guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return "?" }
  return (Unmanaged<CFArray>.fromOpaque(pointer).takeUnretainedValue() as? [String])?.first ?? "?"
}

func current() -> String { language(TISCopyCurrentKeyboardInputSource().takeRetainedValue()) }

func layouts(enabled: Bool) -> [TISInputSource] {
  let filter = [kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String] as CFDictionary
  return TISCreateInputSourceList(filter, !enabled)?.takeRetainedValue() as? [TISInputSource] ?? []
}

func press(_ code: CGKeyCode, _ flags: CGEventFlags) {
  for down in [true, false] {
    let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: code, keyDown: down)
    event?.flags = flags
    event?.post(tap: .cghidEventTap)
    usleep(30_000)
  }
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "layout" where arguments.count == 1:
  print(current())
case "enable":
  for wanted in arguments.dropFirst() where !layouts(enabled: true).contains(where: { language($0) == wanted }) {
    guard let source = layouts(enabled: false).first(where: { language($0) == wanted }) else { fail("no layout for \(wanted)") }
    guard TISEnableInputSource(source) == noErr else { fail("macOS did not enable a layout for \(wanted)") }
  }
case "layout":
  guard let source = layouts(enabled: true).first(where: { language($0) == arguments[1] }) else { fail("no \(arguments[1])") }
  TISSelectInputSource(source)
  for _ in 0..<20 where current() != arguments[1] { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
  guard current() == arguments[1] else { fail("the layout stays \(current())") }
case "keys":
  // A key code of a US keyboard, with ^ in front when Shift is held.
  for item in arguments.dropFirst() {
    guard let code = CGKeyCode(item.drop { $0 == "^" }) else { fail("no key \(item)") }
    press(code, item.hasPrefix("^") ? .maskShift : [])
  }
case "spells":
  // macOS lists a language before its dictionary is there, and accepts every word until then.
  let nonsense = ["en": "zzxqj", "uk": "ґґжщ"], known = ["en": "hello", "uk": "привіт"]
  for language in arguments.dropFirst() {
    let right = { (word: String) in
      NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0, language: language, wrap: false,
                                          inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
    }
    guard let word = known[language], let wrong = nonsense[language], right(word), !right(wrong) else {
      fail("no dictionary for \(language)")
    }
  }
default:
  fail("commands: layout [LANGUAGE], enable LANGUAGE..., keys CODE..., spells LANGUAGE...")
}
