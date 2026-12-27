import Foundation

/// Words whose fix the user undid, as typed: they are never fixed again. One word per line in a
/// file readable by the user only.
public final class Exceptions {
  private let storage: PrivateFile
  /// A file that cannot be read is left as it is, never written over.
  private var isReadable: Bool
  private var stored: Set<String>
  /// False while the newest words are only in memory.
  public private(set) var isSaved = true

  public init(file: URL) {
    storage = PrivateFile(url: file)
    let data = storage.read()
    isReadable = data != nil
    stored = Set(String(decoding: data ?? Data(), as: UTF8.self).split(separator: "\n").map(String.init))
  }

  public static var defaultFile: URL {
    CorrectionHistory.defaultFile.deletingLastPathComponent().appendingPathComponent("exceptions.txt")
  }

  public var file: URL { storage.url }
  public var words: [String] { stored.sorted() }
  /// Also false for a file without known words, so it can still be cleared.
  public var isEmpty: Bool { stored.isEmpty && storage.isAbsent }

  public func contains(_ typed: String) -> Bool {
    stored.contains(Self.key(typed))
  }

  public func add(_ typed: String) {
    stored.insert(Self.key(typed))
    isSaved = save()
  }

  /// False when the change could not be saved; the words then stay.
  public func remove(_ words: Set<String>) -> Bool {
    let previous = stored
    stored.subtract(words)
    guard save() else {
      stored = previous
      return false
    }
    isSaved = true
    return true
  }

  /// False when the file could not be removed.
  public func clear() -> Bool {
    guard storage.remove() else { return false }
    stored = []
    isReadable = true
    isSaved = true
    return true
  }

  private func save() -> Bool {
    guard isReadable else { return false }
    if stored.isEmpty { return storage.remove() }
    return storage.write(Data((words.joined(separator: "\n") + "\n").utf8))
  }

  /// The word without case and without the punctuation around it.
  static func key(_ typed: String) -> String {
    let word = typed.lowercased()
    guard let start = word.firstIndex(where: \.isLetter), let end = word.lastIndex(where: \.isLetter) else { return word }
    return String(word[start...end])
  }
}
