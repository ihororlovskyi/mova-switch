import Foundation
import Testing
@testable import MovaSwitchCore

struct AppVersionTests {
  @Test func releaseCandidateShowsSuffixCommitAndDate() {
    let version = AppVersion(info: [
      "CFBundleShortVersionString": "0.0.2", "AppPrerelease": "rc1",
      "AppCommit": "abc1234", "AppBuildDate": "2026-12-24",
    ])
    #expect(version.line == "Version v0.0.2-rc1 (abc1234)")
    #expect(version.releaseLine == "Released 24 Dec 2026")
  }

  @Test func buildNumberAloneMakesAnotherBuild() {
    func id(_ build: String) -> String {
      AppVersion(info: ["CFBundleShortVersionString": "0.0.2", "CFBundleVersion": build]).buildID
    }
    #expect(id("3") != id("4"))
    #expect(id("3") == id("3"))
  }

  @Test func dayHasTwoDigits() {
    #expect(AppVersion(info: ["AppBuildDate": "2026-12-04"]).releaseLine == "Released 04 Dec 2026")
  }

  @Test func missingKeysHideTheirParts() {
    let version = AppVersion(info: ["CFBundleShortVersionString": "0.0.2", "AppBuildDate": "24.12.2026"])
    #expect(version.line == "Version v0.0.2")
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
    #expect(try check(tag: "v0.0.10") == .available("0.0.10"))
    #expect(try check(tag: "0.0.3") == .available("0.0.3"))
    #expect(try check(tag: "v0.0.2") == .current)
    #expect(try check(tag: "v0.0.1") == .ahead)
  }

  @Test func releaseCandidateIsOlderThanItsRelease() throws {
    #expect(try check(tag: "v0.0.2", prerelease: "rc1") == .available("0.0.2"))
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

  private let release = AppVersion(info: ["CFBundleShortVersionString": "0.0.2"])

  @Test func homebrewNeedsTheCaskroomOfThisVersion() {
    let method = UpdateMethod.detect(bundlePath: app, sourceDirectory: nil, version: release, isPublished: true) {
      $0.hasSuffix("Caskroom/mova-switch/0.0.2")
    }
    #expect(method.command == "brew update && brew upgrade --cask mova-switch")
    let leftover = UpdateMethod.detect(bundlePath: app, sourceDirectory: nil, version: release, isPublished: true) {
      $0.hasSuffix("Caskroom/mova-switch/0.0.1")
    }
    #expect(leftover == .unknown)
  }

  @Test func localBuildNeverGetsTheHomebrewCommand() {
    #expect(UpdateMethod.detect(bundlePath: app, sourceDirectory: nil, version: release, isPublished: false) { _ in true } == .unknown)
  }

  @Test func releaseCandidateNeverGetsTheHomebrewCommand() {
    let candidate = AppVersion(info: ["CFBundleShortVersionString": "0.0.2", "AppPrerelease": "rc1"])
    #expect(UpdateMethod.detect(bundlePath: app, sourceDirectory: nil, version: candidate, isPublished: true) { _ in true } == .unknown)
  }

  @Test func cloneStampWinsOverALeftoverCaskroom() {
    let method = UpdateMethod.detect(bundlePath: app, sourceDirectory: "/Users/me/my code", version: release, isPublished: true) { _ in true }
    #expect(method.command == "(cd '/Users/me/my code' && sh install.sh update)")
  }

  @Test(arguments: ["relative/path", "/it's", "/two\nlines"])
  func unsafeFoldersGiveNoCommand(folder: String) {
    #expect(UpdateMethod.detect(bundlePath: app, sourceDirectory: folder, version: release, isPublished: true) { _ in true } == .unknown)
  }

  @Test func missingCloneOrOtherPlaceGivesNoCommand() {
    #expect(UpdateMethod.detect(bundlePath: app, sourceDirectory: "/gone", version: release, isPublished: true) { _ in false }.command == nil)
    #expect(UpdateMethod.detect(bundlePath: "/tmp/MovaSwitch.app", sourceDirectory: nil, version: release, isPublished: true) { _ in true } == .unknown)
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

  @Test func theTotalStartsFromTheRecordedFixesOnce() {
    let defaults = makeDefaults()
    Settings(defaults: defaults).startCorrectionTotal(from: 84)
    #expect(Settings(defaults: defaults).correctionTotal == 84)
    Settings(defaults: defaults).correctionTotal += 1
    Settings(defaults: defaults).startCorrectionTotal(from: 3)
    #expect(Settings(defaults: defaults).correctionTotal == 85)
  }

  @Test func enabledSurvivesARestart() {
    let defaults = makeDefaults()
    Settings(defaults: defaults).isEnabled = false
    #expect(!Settings(defaults: defaults).isEnabled)
    Settings(defaults: defaults).isEnabled = true
    #expect(Settings(defaults: defaults).isEnabled)
  }

  @Test func eachBuildIsNotedOnce() {
    let settings = Settings(defaults: makeDefaults())
    #expect(settings.noteLaunch(of: "0.0.2 a"))
    #expect(!settings.noteLaunch(of: "0.0.2 a"))
    #expect(settings.noteLaunch(of: "0.0.2 b"))
    #expect(!settings.noteLaunch(of: "0.0.2 a"))
  }

  @Test func onePermissionPageAtATime() {
    #expect(MissingPermission.first(canListen: false, canPost: false) == .inputMonitoring)
    #expect(MissingPermission.first(canListen: false, canPost: true) == .inputMonitoring)
    #expect(MissingPermission.first(canListen: true, canPost: false) == .accessibility)
    #expect(MissingPermission.first(canListen: true, canPost: true) == nil)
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
    // Each write replaces the file as a whole and leaves nothing beside it.
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["corrections.jsonl"])
    #expect(history.clear())
    #expect(history.isEmpty)
    #expect(history.entries().isEmpty)
  }

  @Test func isEmptyWaitsForTheFirstWrite() {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    history.record("перше")
    #expect(!history.isEmpty)
  }

  @Test func leftoverDraftCountsAsHistoryAndIsCleared() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let files = FileManager.default
    defer { try? files.removeItem(at: folder) }
    try files.createDirectory(at: folder, withIntermediateDirectories: false)
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    try Data("слово".utf8).write(to: history.draft)
    #expect(!history.isEmpty)
    #expect(history.clear())
    #expect(history.isEmpty)
    #expect(!files.fileExists(atPath: history.draft.path))
  }

  @Test func failedWriteKeepsTheEarlierHistory() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let files = FileManager.default
    defer {
      try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
      try? files.removeItem(at: folder)
    }
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    history.record("перше")
    #expect(history.entries().count == 1)
    try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    history.record("друге")
    #expect(history.entries().map(\.text) == ["перше"])
    // A file that cannot be removed is reported, so the app can say so.
    #expect(!history.clear())
    // Also when the folder cannot be searched and the file only looks absent.
    try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: folder.path)
    #expect(!history.clear())
    // So Clear History stays available to try again.
    #expect(!history.isEmpty)
  }

  @Test func unreadableHistoryIsNotWrittenOver() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let files = FileManager.default
    defer { try? files.removeItem(at: folder) }
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    history.record("перше")
    #expect(history.entries().count == 1)
    try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: history.file.path)
    history.record("друге")
    #expect(history.entries().isEmpty)
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: history.file.path)
    #expect(history.entries().map(\.text) == ["перше"])
  }

  @Test(arguments: [(0, "0"), (7, "7"), (42, "42"), (99, "99"), (100, "99+"), (127, "99+")])
  func badge(count: Int, text: String) {
    #expect(BadgeText.text(for: count) == text)
  }
}
