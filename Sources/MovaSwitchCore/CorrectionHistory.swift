import Foundation

/// The corrected words the user agreed to record, one JSON object per line, readable by the
/// user only. Nothing here runs unless the caller records: the setting is off by default.
public final class CorrectionHistory: @unchecked Sendable {
  public struct Entry: Codable, Equatable, Sendable {
    public let date: Date
    public let text: String
  }

  public static let limit = 1000

  public let file: URL
  /// The next content while it is being written; it stays behind when a write is cut off.
  var draft: URL { file.appendingPathExtension("new") }
  /// Writes happen here, so recording never delays typing.
  private let queue = DispatchQueue(label: "mova-switch.history")

  public init(file: URL) {
    self.file = file
  }

  public static var defaultFile: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("com.ihororlovskyi.mova-switch/corrections.jsonl")
  }

  /// True only when no words are on disk for certain: a file that cannot be looked at counts
  /// as history, so it can still be cleared and the failure explained. Waits for pending writes.
  public var isEmpty: Bool {
    queue.sync {
      [file, draft].allSatisfy { url in
        do {
          _ = try FileManager.default.attributesOfItem(atPath: url.path)
          return false
        } catch {
          return (error as? CocoaError)?.code == .fileReadNoSuchFile
        }
      }
    }
  }

  public func entries() -> [Entry] {
    queue.sync { read() }
  }

  public func record(_ text: String, date: Date = Date()) {
    queue.async { [self] in
      var entries = read()
      entries.append(Entry(date: date, text: text))
      write(entries.suffix(Self.limit))
    }
  }

  /// False when the file could not be removed.
  @discardableResult
  public func clear() -> Bool {
    queue.sync {
      // The draft too: it holds words. Only "there is no such file" counts as removed.
      [file, draft].map { url in
        do {
          try FileManager.default.removeItem(at: url)
          return true
        } catch {
          return (error as? CocoaError)?.code == .fileNoSuchFile
        }
      }.allSatisfy { $0 }
    }
  }

  private func read() -> [Entry] {
    guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return text.split(separator: "\n").compactMap { try? decoder.decode(Entry.self, from: Data($0.utf8)) }
  }

  private func write(_ entries: ArraySlice<Entry>) {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = entries.reduce(into: Data()) { data, entry in
      guard let line = try? encoder.encode(entry) else { return }
      data.append(line)
      data.append(0x0A)
    }
    let files = FileManager.default
    let folder = file.deletingLastPathComponent()
    try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    // The new content goes into a private file beside the old one and replaces it in one
    // step, so a failed or interrupted write keeps the earlier history.
    defer { try? files.removeItem(at: draft) }
    guard files.createFile(atPath: draft.path, contents: nil, attributes: [.posixPermissions: 0o600]),
          let handle = try? FileHandle(forWritingTo: draft) else { return }
    do {
      try handle.write(contentsOf: data)
      try handle.close()
    } catch {
      return
    }
    _ = rename(draft.path, file.path)
  }
}
