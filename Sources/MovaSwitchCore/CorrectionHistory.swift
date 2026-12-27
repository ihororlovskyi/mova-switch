import Foundation

/// The corrected words the user agreed to record, one JSON object per line, readable by the
/// user only. Nothing here runs unless the caller records: the setting is off by default.
public final class CorrectionHistory: @unchecked Sendable {
  public struct Entry: Codable, Equatable, Sendable {
    public let date: Date
    public let text: String
  }

  public static let limit = 1000

  private let storage: PrivateFile
  public var file: URL { storage.url }
  var draft: URL { storage.draft }
  /// Writes happen here, so recording never delays typing.
  private let queue = DispatchQueue(label: "mova-switch.history")
  /// Counts the calls of `record`, all on the main thread.
  private var lastNumber = 0
  /// The last line of the file, when it was written since launch. Only used on the queue.
  private var newestNumber: Int?

  public init(file: URL) {
    storage = PrivateFile(url: file)
  }

  public static var defaultFile: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("com.ihororlovskyi.mova-switch/corrections.jsonl")
  }

  /// True only when no words are on disk for certain: a file that cannot be looked at counts
  /// as history, so it can still be cleared and the failure explained. Waits for pending writes.
  public var isEmpty: Bool {
    queue.sync { storage.isAbsent }
  }

  public func entries() -> [Entry] {
    queue.sync {
      (lines() ?? []).compactMap { try? Self.decoder.decode(Entry.self, from: $0) }
    }
  }

  /// Returns the number that takes this entry back with `removeLast`.
  @discardableResult
  public func record(_ text: String, date: Date = Date()) -> Int {
    lastNumber += 1
    let number = lastNumber
    queue.async { [self] in
      let encoder = JSONEncoder()
      encoder.dateEncodingStrategy = .iso8601
      // A history that cannot be read is left as it is, never written over.
      guard var lines = lines(), let line = try? encoder.encode(Entry(date: date, text: text)) else { return }
      lines.append(line)
      if write(lines.suffix(Self.limit)) { newestNumber = number }
    }
    return number
  }

  /// Drops the newest entry when it is this one and was written: its fix was undone.
  public func removeLast(_ number: Int) {
    queue.async { [self] in
      guard number == newestNumber, var lines = lines(), !lines.isEmpty else { return }
      lines.removeLast()
      if lines.isEmpty ? storage.remove() : write(lines[...]) { newestNumber = nil }
    }
  }

  /// False when the file could not be removed.
  @discardableResult
  public func clear() -> Bool {
    queue.sync {
      newestNumber = nil
      return storage.remove()
    }
  }

  /// The stored lines, none when there is no file yet; nil when the file cannot be read.
  private func lines() -> [Data]? {
    storage.read()?.split(separator: 0x0A).map { Data($0) }
  }

  private func write(_ lines: ArraySlice<Data>) -> Bool {
    storage.write(lines.reduce(into: Data()) { data, line in
      data.append(line)
      data.append(0x0A)
    })
  }

  private static let decoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }()
}
