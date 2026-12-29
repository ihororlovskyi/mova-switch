// Types into a window of its own and reads the menu of the running MovaSwitch.
// Run by scripts/check-rc.sh, which starts that copy with an empty home folder.
import AppKit
import Carbon

setvbuf(stdout, nil, _IOLBF, 0)
// Never keeps the keyboard for long, whatever goes wrong.
alarm(60)

/// The layout to go back to, once the typing has begun.
var layoutBefore: TISInputSource?

func stop(_ message: String) -> Never {
  if let layoutBefore { TISSelectInputSource(layoutBefore) }
  print("STOPPED: \(message)")
  exit(2)
}

var failures = 0
func check(_ name: String, _ passed: Bool, _ found: @autoclosure () -> String) {
  print(passed ? "ok    \(name)" : "FAIL  \(name): \(found())")
  if !passed { failures += 1 }
}

/// Handles the events of the window meanwhile: there is no `app.run()` here.
func wait(_ seconds: Double) {
  let end = Date(timeIntervalSinceNow: seconds)
  while let event = NSApplication.shared.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) {
    NSApplication.shared.sendEvent(event)
  }
}

/// Gives the app up to three seconds.
func eventually(_ condition: () -> Bool) -> Bool {
  for _ in 0..<30 {
    if condition() { return true }
    wait(0.1)
  }
  return condition()
}

// MARK: - The menu of MovaSwitch

struct Menu {
  private let icon: AXUIElement

  init() {
    guard AXIsProcessTrusted() else { stop("allow the terminal in Privacy & Security > Accessibility") }
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.ihororlovskyi.mova-switch").first
    else { stop("MovaSwitch is not running") }
    let element = AXUIElementCreateApplication(app.processIdentifier)
    guard let bar = Self.value(element, "AXExtrasMenuBar"),
          let icon = Self.children(bar as! AXUIElement).first else { stop("MovaSwitch has no menu bar icon") }
    self.icon = icon
  }

  private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
  }

  private static func children(_ element: AXUIElement) -> [AXUIElement] {
    value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
  }

  private var rows: [(title: String, element: AXUIElement)] {
    Self.children(icon).flatMap(Self.children).map { (Self.value($0, kAXTitleAttribute) as? String ?? "", $0) }
  }

  func has(_ title: String) -> Bool { rows.contains { $0.title == title } }

  func number(_ title: String) -> Int {
    rows.first { $0.title.hasPrefix(title) }.flatMap { Int($0.title.dropFirst(title.count)) } ?? -1
  }

  var session: Int { number("Corrections this session: ") }
  var total: Int { number("Corrections total: ") }

  var isEnabled: Bool {
    rows.first { $0.title == "Enabled" }.flatMap { Self.value($0.element, kAXMenuItemMarkCharAttribute) as? String }?.isEmpty == false
  }

  /// VoiceOver hears it; the gray icon has the same state.
  var iconSaysOff: Bool {
    [kAXTitleAttribute, kAXDescriptionAttribute].contains { (Self.value(icon, $0) as? String)?.hasPrefix("MovaSwitch, off") == true }
  }

  func toggleEnabled() {
    guard let row = rows.first(where: { $0.title == "Enabled" }) else { stop("no Enabled row") }
    AXUIElementPerformAction(row.element, kAXPressAction as CFString)
  }
}

let menu = Menu()
let mode = CommandLine.arguments.dropFirst().first
let argument = CommandLine.arguments.dropFirst(2).first ?? ""

if mode == "restarted" {
  check("the total stays after a restart", menu.total == Int(argument), "\(menu.total) instead of \(argument)")
  check("the session starts from 0", menu.session == 0, "\(menu.session)")
  exit(failures == 0 ? 0 : 1)
}

// MARK: - Typing

func layout(_ language: String) -> TISInputSource {
  let filter = [
    kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String,
    kTISPropertyInputSourceIsEnabled as String: true,
  ] as CFDictionary
  let sources = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] ?? []
  guard let source = sources.first(where: { languageOf($0) == language }) else { stop("no enabled layout for \(language)") }
  return source
}

func languageOf(_ source: TISInputSource) -> String? {
  guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return nil }
  return (Unmanaged<CFArray>.fromOpaque(pointer).takeUnretainedValue() as? [String])?.first
}

var current: String { languageOf(TISCopyCurrentKeyboardInputSource().takeRetainedValue()) ?? "?" }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.finishLaunching()
let window = NSWindow(
  contentRect: NSRect(x: 0, y: 0, width: 420, height: 90), styleMask: [.titled], backing: .buffered, defer: false
)
window.title = "Checking MovaSwitch - do not type"
let text = NSTextView(frame: window.contentView!.bounds)
text.font = .systemFont(ofSize: 24)
text.isAutomaticSpellingCorrectionEnabled = false
text.isAutomaticTextReplacementEnabled = false
text.isAutomaticTextCompletionEnabled = false
window.contentView!.addSubview(text)

func press(_ key: CGKeyCode, _ flags: CGEventFlags = []) {
  // The keys must not land in the window of another app.
  guard app.isActive, window.isKeyWindow else { stop("another app came to the front") }
  for isDown in [true, false] {
    let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: key, keyDown: isDown)!
    event.flags = flags
    event.post(tap: .cghidEventTap)
  }
  wait(0.06)
}

/// The keys of a word and Space, in an empty field.
func type(_ keys: [CGKeyCode], in language: String) {
  text.string = ""
  TISSelectInputSource(layout(language))
  wait(0.7)
  for (index, key) in keys.enumerated() {
    press(key)
    // At most one letter goes astray when the window loses the keyboard right after the check.
    guard eventually({ text.string.count == index + 1 }) else { stop("a typed letter did not arrive") }
  }
  press(49)
}

let ghbdsn: [CGKeyCode] = [5, 4, 11, 2, 1, 45]
let hello: [CGKeyCode] = [4, 14, 37, 37, 31]

guard menu.has("Input Monitoring: allowed"), menu.has("Accessibility: allowed") else { stop("a permission is missing") }
_ = (layout("en"), layout("uk"))

/// Real input would mix with the typed keys.
func isIdle() -> Bool {
  CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!) > 5
}
for _ in 0..<30 where !isIdle() { wait(1) }
guard isIdle() else { stop("the keyboard or the mouse is in use") }

if mode == "ready" { exit(0) }

if !menu.isEnabled { menu.toggleEnabled() }
guard eventually({ menu.isEnabled }), menu.session == 0 else { stop("MovaSwitch is off or was not restarted") }
let total = menu.total
let appBefore = NSWorkspace.shared.frontmostApplication
layoutBefore = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
window.center()
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
window.makeFirstResponder(text)
guard eventually({ app.isActive && window.isKeyWindow }) else { stop("the window did not come to the front") }

type(ghbdsn, in: "en")
check("ghbdsn becomes привіт", eventually { text.string == "привіт " }, text.string)
check("the layout becomes Ukrainian", eventually { current == "uk" }, current)
check("both counts grow by 1", eventually { menu.session == 1 && menu.total == total + 1 }, "\(menu.session), \(menu.total)")

type(hello, in: "uk")
check("руддщ becomes hello", eventually { text.string == "hello " }, text.string)
check("the layout becomes English", eventually { current == "en" }, current)
check("both counts grow by 2", eventually { menu.session == 2 && menu.total == total + 2 }, "\(menu.session), \(menu.total)")

press(6, .maskCommand)
check("Cmd-Z brings руддщ back", eventually { text.string == "руддщ " }, text.string)
check("Cmd-Z brings the layout back", eventually { current == "uk" }, current)
check("Cmd-Z takes 1 off both counts", eventually { menu.session == 1 && menu.total == total + 1 }, "\(menu.session), \(menu.total)")
type(hello, in: "uk")
wait(1.5)
check("the undone word is an exception", text.string == "руддщ ", text.string)

menu.toggleEnabled()
check("Enabled switches off", eventually { !menu.isEnabled }, "still on")
check("the icon says that the app is off", eventually { menu.iconSaysOff }, "it does not")
type(ghbdsn, in: "en")
wait(1.5)
check("nothing is fixed while it is off", text.string == "ghbdsn ", text.string)
menu.toggleEnabled()
check("Enabled switches on", eventually { menu.isEnabled }, "still off")
type(ghbdsn, in: "en")
check("fixes work again", eventually { text.string == "привіт " }, text.string)

// Three fixes, one of them undone.
check("the total has grown by 2", eventually { menu.total == total + 2 }, "\(menu.total)")
try String(total + 2).write(toFile: argument, atomically: true, encoding: .utf8)

TISSelectInputSource(layoutBefore)
wait(0.3)
window.orderOut(nil)
appBefore?.activate()
wait(0.3)
exit(failures == 0 ? 0 : 1)
