import Foundation
import Testing
@testable import MovaSwitchCore

struct AppVersionTests {
  @Test func releaseCandidateShowsSuffixCommitAndDate() {
    let version = AppVersion(info: [
      "CFBundleShortVersionString": "0.0.2", "AppPrerelease": "rc1",
      "AppCommit": "abc1234", "AppBuildDate": "2026-12-24",
    ])
    #expect(version.line == "Version 0.0.2-rc1 (abc1234)")
    #expect(version.releaseLine == "Released 24 Dec 2026")
  }

  @Test func missingKeysHideTheirParts() {
    let version = AppVersion(info: ["CFBundleShortVersionString": "0.0.2", "AppBuildDate": "24.12.2026"])
    #expect(version.line == "Version 0.0.2")
    #expect(version.releaseLine == nil)
    #expect(AppVersion(info: [:]).line == nil)
  }

  @Test(arguments: ["0.0", "0.0.x", "0.0.02", "0.0.2-rc1", "vv0.0.2", ""])
  func malformedTags(tag: String) {
    #expect(AppVersion.parts(of: tag) == nil)
  }
}

struct UpdateCheckTests {
  private func check(
    tag: String, installed: String = "0.0.2", prerelease: String? = nil,
    status: Int = 200, url: URL = UpdateCheck.endpoint, draft: Bool = false
  ) throws -> UpdateCheck.Result {
    var info = ["CFBundleShortVersionString": installed]
    info["AppPrerelease"] = prerelease
    let body = #"{"tag_name":"\#(tag)","draft":\#(draft),"prerelease":false}"#
    return try UpdateCheck.result(
      data: Data(body.utf8), status: status, url: url, installed: AppVersion(info: info)
    )
  }

  @Test func comparesNumbers() throws {
    #expect(try check(tag: "v0.0.10") == .available("v0.0.10"))
    #expect(try check(tag: "0.0.3") == .available("v0.0.3"))
    #expect(try check(tag: "v0.0.2") == .current)
    #expect(try check(tag: "v0.0.1") == .ahead)
  }

  @Test func releaseCandidateIsOlderThanItsRelease() throws {
    #expect(try check(tag: "v0.0.2", prerelease: "rc1") == .available("v0.0.2"))
    #expect(try check(tag: "v0.0.1", prerelease: "rc1") == .ahead)
  }

  @Test func rejectsBadAnswers() {
    #expect(throws: UpdateCheck.Failure.limited) { try check(tag: "v0.0.3", status: 403) }
    #expect(throws: UpdateCheck.Failure.response) { try check(tag: "v0.0.3", status: 500) }
    #expect(throws: UpdateCheck.Failure.response) { try check(tag: "v0.0.3", draft: true) }
    #expect(throws: UpdateCheck.Failure.response) { try check(tag: "nightly") }
    #expect(throws: UpdateCheck.Failure.response) {
      try check(tag: "v0.0.3", url: URL(string: "https://example.com")!)
    }
    #expect(throws: UpdateCheck.Failure.version) { try check(tag: "v0.0.3", installed: "") }
  }
}

struct UpdateMethodTests {
  private let app = UpdateMethod.application

  @Test func homebrewNeedsTheCaskroom() {
    let method = UpdateMethod.detect(bundlePath: app, sourceDirectory: nil) { $0.hasSuffix("Caskroom/mova-switch") }
    #expect(method.command == "brew update && brew upgrade --cask mova-switch")
    #expect(UpdateMethod.detect(bundlePath: app, sourceDirectory: nil) { _ in false } == .unknown)
  }

  @Test func cloneStampWinsOverALeftoverCaskroom() {
    let method = UpdateMethod.detect(bundlePath: app, sourceDirectory: "/Users/me/my code") { _ in true }
    #expect(method.command == "(cd '/Users/me/my code' && sh install.sh update)")
  }

  @Test(arguments: ["relative/path", "/it's", "/two\nlines"])
  func unsafeFoldersGiveNoCommand(folder: String) {
    #expect(UpdateMethod.detect(bundlePath: app, sourceDirectory: folder) { _ in true } == .unknown)
  }

  @Test func missingCloneOrOtherPlaceGivesNoCommand() {
    #expect(UpdateMethod.detect(bundlePath: app, sourceDirectory: "/gone") { _ in false }.command == nil)
    #expect(UpdateMethod.detect(bundlePath: "/tmp/MovaSwitch.app", sourceDirectory: nil) { _ in true } == .unknown)
  }
}

struct SettingsAndHistoryTests {
  private func makeDefaults() -> UserDefaults {
    let name = "mova-switch.tests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }

  @Test func recordingIsOffUntilSwitchedOn() {
    let settings = Settings(defaults: makeDefaults())
    #expect(!settings.recordsWords)
    #expect(settings.isEnabled)
    settings.recordsWords = true
    #expect(settings.recordsWords)
  }

  @Test func eachBuildIsNotedOnce() {
    let settings = Settings(defaults: makeDefaults())
    #expect(settings.noteLaunch(of: "0.0.2 a"))
    #expect(!settings.noteLaunch(of: "0.0.2 a"))
    #expect(settings.noteLaunch(of: "0.0.2 b"))
  }

  @Test func historyIsPrivateCappedAndClearable() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    #expect(history.isEmpty)
    for index in 0...CorrectionHistory.limit { history.record("слово \(index)\n\"a\"") }
    let entries = history.entries()
    #expect(entries.count == CorrectionHistory.limit)
    #expect(entries.first?.text == "слово 1\n\"a\"")
    let mode = try FileManager.default.attributesOfItem(atPath: history.file.path)[.posixPermissions] as? Int
    #expect(mode == 0o600)
    #expect(history.clear())
    #expect(history.isEmpty)
    #expect(history.entries().isEmpty)
  }

  @Test(arguments: [(0, "0"), (7, "7"), (42, "42"), (99, "99"), (100, "99+"), (127, "99+")])
  func badge(count: Int, text: String) {
    #expect(BadgeText.text(for: count) == text)
  }
}
