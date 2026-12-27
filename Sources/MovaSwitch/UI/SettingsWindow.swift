import AppKit
import SwiftUI

/// What the Settings window shows and changes. The app delegate supplies the effects.
final class SettingsModel: ObservableObject {
  @Published var launchesAtLogin = false
  /// Why Launch at Login is not in the state the user asked for.
  @Published var loginNote: String?
  @Published var isEnabled = true
  @Published var showsInDock = false
  @Published var recordsWords = false
  @Published var hasHistory = false
  @Published var historyHasUndoneEntry = false
  @Published var exceptions: [String] = []
  /// Also true for a file that could not be read.
  @Published var hasExceptions = false
  @Published var areExceptionsSaved = true
  @Published var canListen = false
  @Published var canPost = false

  var setLaunchesAtLogin: (Bool) -> Void = { _ in }
  var setEnabled: (Bool) -> Void = { _ in }
  var setShowsInDock: (Bool) -> Void = { _ in }
  var setRecordsWords: (Bool) -> Void = { _ in }
  var clearHistory: () -> Void = {}
  var removeExceptions: (Set<String>) -> Void = { _ in }
  var clearExceptions: () -> Void = {}
  var openPrivacySettings: () -> Void = {}
}

struct SettingsView: View {
  @ObservedObject var model: SettingsModel
  @State private var selection: Set<String> = []
  private static let exceptionHeight: CGFloat = 24

  var body: some View {
    Form {
      Section("General") {
        row("Enabled", model.isEnabled) { model.setEnabled($0) }
        row("Launch at Login", model.launchesAtLogin) { model.setLaunchesAtLogin($0) }
        if let note = model.loginNote { caption(note) }
        row("Show in Dock", model.showsInDock) { model.setShowsInDock($0) }
      }
      Section("Correction history") {
        Text("Count always kept")
        VStack(alignment: .leading, spacing: 4) {
          // One row, as in the approved design: the button belongs to the checkbox above it.
          Toggle("Record corrected words", isOn: binding(model.recordsWords) { model.setRecordsWords($0) })
            .toggleStyle(.checkbox)
          caption("Stored only on this Mac. May contain anything you type.")
            .padding(.leading, 20)
          if model.historyHasUndoneEntry {
            caption("macOS did not let MovaSwitch remove an undone fix from the history. Clear it to remove the word.")
              .padding(.leading, 20)
          }
          HStack {
            Spacer()
            Button("Clear History…") { model.clearHistory() }
              .disabled(!model.hasHistory)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      Section("Exceptions") {
        caption("Press ⌘Z right after a fix to undo it. The word is saved here and is not fixed again.")
        if !model.areExceptionsSaved {
          caption("macOS did not let MovaSwitch save the newest exceptions. They work until it quits.")
        }
        if !model.exceptions.isEmpty {
          // A list never scrolls inside a grouped form, so it has its full height in a scroll view.
          ScrollView {
            List(model.exceptions, id: \.self, selection: $selection) { Text($0) }
              .listStyle(.plain)
              .environment(\.defaultMinListRowHeight, Self.exceptionHeight)
              .frame(height: CGFloat(model.exceptions.count) * Self.exceptionHeight)
          }
          .environment(\.isScrollEnabled, true)
          .frame(height: 96)
          .background(Color(nsColor: .controlBackgroundColor))
          .border(.separator)
        }
        HStack {
          Spacer()
          Button("Remove") {
            model.removeExceptions(selection)
            selection = []
          }
          .disabled(selection.isEmpty)
          Button("Clear Exceptions…") { model.clearExceptions() }
            .disabled(!model.hasExceptions)
        }
      }
      Section("Permissions") {
        permission("Input Monitoring", model.canListen)
        permission("Accessibility", model.canPost)
        if !model.canListen || !model.canPost {
          HStack {
            Spacer()
            Button("Open Privacy Settings…") { model.openPrivacySettings() }
          }
        }
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .fixedSize(horizontal: false, vertical: true)
    .frame(width: 440)
  }

  private func row(_ title: String, _ value: Bool, set: @escaping (Bool) -> Void) -> some View {
    // Not LabeledContent: it aligns by text baseline, which lifts a checkbox without a label.
    HStack(alignment: .center) {
      Text(title).accessibilityHidden(true)
      Spacer()
      Toggle(title, isOn: binding(value, set: set))
        .toggleStyle(.checkbox)
        .labelsHidden()
    }
  }

  private func permission(_ title: String, _ allowed: Bool) -> some View {
    LabeledContent(title) { Text(allowed ? "Allowed" : "Not allowed") }
  }

  private func caption(_ text: String) -> some View {
    Text(text)
      .font(.callout)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func binding(_ value: Bool, set: @escaping (Bool) -> Void) -> Binding<Bool> {
    Binding(get: { value }, set: set)
  }
}

enum SettingsWindow {
  static func make(model: SettingsModel) -> AppWindow {
    let window = AppWindow.make(title: "MovaSwitch Settings")
    let controller = NSHostingController(rootView: SettingsView(model: model))
    controller.sizingOptions = .preferredContentSize
    window.contentViewController = controller
    window.setContentSize(controller.view.fittingSize)
    return window
  }
}
