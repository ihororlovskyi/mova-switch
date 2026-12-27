import Foundation
import Testing
@testable import MovaSwitchCore

struct UndoTests {
  private let fix = LastFix(typed: "f wt", replacement: "а це", word: "wt", layoutID: "uk")

  private func temporaryFolder() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  }

  @Test func undoWorksRightAfterTheFix() {
    #expect(fix.canUndo(age: .seconds(1), isCaretInPlace: true, layoutID: "uk", isSecureInput: false))
  }

  @Test func everyReasonEndsTheUndo() {
    #expect(!fix.canUndo(age: .seconds(10), isCaretInPlace: true, layoutID: "uk", isSecureInput: false))
    #expect(!fix.canUndo(age: .seconds(1), isCaretInPlace: false, layoutID: "uk", isSecureInput: false))
    #expect(!fix.canUndo(age: .seconds(1), isCaretInPlace: true, layoutID: "abc", isSecureInput: false))
    #expect(!fix.canUndo(age: .seconds(1), isCaretInPlace: true, layoutID: nil, isSecureInput: false))
    #expect(!fix.canUndo(age: .seconds(1), isCaretInPlace: true, layoutID: "uk", isSecureInput: true))
  }

  @Test(arguments: ["ghbdsn", "Ghbdsn", "GHBDSN", "ghbdsn.", "\"ghbdsn!"])
  func exceptionIgnoresCaseAndPunctuation(typed: String) {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let exceptions = Exceptions(file: folder.appendingPathComponent("exceptions.txt"))
    #expect(!exceptions.contains(typed))
    exceptions.add("Ghbdsn,")
    #expect(exceptions.contains(typed))
    #expect(!exceptions.contains("ghbdsnn"))
    #expect(exceptions.words == ["ghbdsn"])
  }

  @Test func exceptionsArePrivateAndSurviveARelaunch() throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("exceptions.txt")
    let exceptions = Exceptions(file: file)
    #expect(exceptions.isEmpty)
    exceptions.add("ghbdsn")
    exceptions.add("руддщ")
    let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
    #expect(mode == 0o600)
    let reopened = Exceptions(file: file)
    #expect(reopened.words == ["ghbdsn", "руддщ"])
    #expect(reopened.remove(["ghbdsn"]))
    #expect(!reopened.contains("ghbdsn"))
    #expect(Exceptions(file: file).words == ["руддщ"])
    // The last word takes the file with it.
    #expect(reopened.remove(["руддщ"]))
    #expect(reopened.isEmpty)
  }

  @Test func clearRemovesTheFile() {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let exceptions = Exceptions(file: folder.appendingPathComponent("exceptions.txt"))
    exceptions.add("ghbdsn")
    #expect(exceptions.clear())
    #expect(exceptions.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: exceptions.file.path))
  }

  @Test func unreadableExceptionsAreNotWrittenOver() throws {
    let folder = temporaryFolder()
    let files = FileManager.default
    defer { try? files.removeItem(at: folder) }
    let file = folder.appendingPathComponent("exceptions.txt")
    Exceptions(file: file).add("ghbdsn")
    try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
    let blind = Exceptions(file: file)
    #expect(blind.words.isEmpty)
    #expect(!blind.isEmpty)
    blind.add("руддщ")
    // It still counts until the app quits.
    #expect(blind.contains("руддщ"))
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    #expect(Exceptions(file: file).words == ["ghbdsn"])
  }

  @Test func undoneFixLeavesTheHistory() {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    let first = history.record("перше")
    let second = history.record("друге")
    history.removeLast(first)
    #expect(history.entries().map(\.text) == ["перше", "друге"])
    history.removeLast(second)
    #expect(history.entries().map(\.text) == ["перше"])
    // Only the newest fix can be undone, and only once.
    history.removeLast(second)
    #expect(history.entries().map(\.text) == ["перше"])
    history.removeLast(history.record("друге"))
    #expect(history.entries().map(\.text) == ["перше"])
    #expect(history.clear())
    history.removeLast(history.record("перше"))
    #expect(history.isEmpty)
  }

  @Test func undoOfAFixThatWasNotRecordedKeepsTheSameWord() throws {
    let folder = temporaryFolder()
    let files = FileManager.default
    defer { try? files.removeItem(at: folder) }
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    let date = Date(timeIntervalSince1970: 1_000)
    history.record("слово", date: date)
    #expect(history.entries().count == 1)
    try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: history.file.path)
    let lost = history.record("слово", date: date)
    #expect(!history.isEmpty)
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: history.file.path)
    history.removeLast(lost)
    #expect(history.entries() == [.init(date: date, text: "слово")])
  }

  @Test func undoKeepsALineAddedByHand() throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    let number = history.record("перше")
    #expect(history.entries().count == 1)
    let handle = try FileHandle(forWritingTo: history.file)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data((#"{"date":"2026-12-27T10:00:00Z","text":"друге"}"# + "\n").utf8))
    try handle.close()
    history.removeLast(number)
    #expect(history.entries().map(\.text) == ["перше", "друге"])
    #expect(history.hasUndoneEntry)
  }

  @Test func anUndoneEntryThatStaysIsKnown() throws {
    let folder = temporaryFolder()
    let files = FileManager.default
    let history = CorrectionHistory(file: folder.appendingPathComponent("corrections.jsonl"))
    history.removeLast(history.record("перше"))
    #expect(!history.hasUndoneEntry)
    history.record("перше")
    let number = history.record("друге")
    #expect(history.entries().count == 2)
    // No new file can be made in the folder.
    try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    defer {
      try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
      try? files.removeItem(at: folder)
    }
    history.removeLast(number)
    #expect(history.hasUndoneEntry)
    #expect(!history.clear())
    #expect(history.hasUndoneEntry)
    try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    #expect(history.clear())
    #expect(!history.hasUndoneEntry)
  }

  @Test func aFailedSaveIsKnownAndRemovesNothing() throws {
    let folder = temporaryFolder()
    let files = FileManager.default
    let exceptions = Exceptions(file: folder.appendingPathComponent("exceptions.txt"))
    exceptions.add("ghbdsn")
    #expect(exceptions.isSaved)
    // No new file can be made in the folder.
    try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    defer {
      try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
      try? files.removeItem(at: folder)
    }
    exceptions.add("руддщ")
    #expect(!exceptions.isSaved)
    #expect(!exceptions.remove(["ghbdsn"]))
    #expect(exceptions.words == ["ghbdsn", "руддщ"])
    try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    #expect(exceptions.remove(["ghbdsn"]))
    #expect(exceptions.isSaved)
    #expect(Exceptions(file: exceptions.file).words == ["руддщ"])
  }
}
