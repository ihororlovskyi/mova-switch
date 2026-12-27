import Carbon

/// Cmd-Z taken from the other apps, only while a fix can be undone. The event tap just listens,
/// so without this the app in front would undo something of its own as well.
final class UndoKey {
  private static let id = EventHotKeyID(signature: OSType(truncatingIfNeeded: syntheticEventMarker), id: 1)

  private let onPress: () -> Void
  private var hotKey: EventHotKeyRef?
  private var handler: EventHandlerRef?

  init(onPress: @escaping () -> Void) {
    self.onPress = onPress
  }

  /// False when macOS did not give the shortcut away.
  func take(keyCode: UInt16) -> Bool {
    release()
    installHandler()
    return RegisterEventHotKey(
      UInt32(keyCode), UInt32(cmdKey), Self.id, GetApplicationEventTarget(), 0, &hotKey
    ) == noErr
  }

  func release() {
    if let hotKey { UnregisterEventHotKey(hotKey) }
    hotKey = nil
  }

  private func installHandler() {
    guard handler == nil else { return }
    var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, _, info in
      if let info { Unmanaged<UndoKey>.fromOpaque(info).takeUnretainedValue().onPress() }
      return noErr
    }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
  }
}
