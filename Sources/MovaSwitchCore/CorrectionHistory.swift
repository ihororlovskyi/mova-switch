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
  /// Writes happen here, so recording never delays typing.
  private let queue = DispatchQueue(label: "mova-switch.history")

  public init(file: URL) {
    self.file = file
  }

  public static var defaultFile: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("com.ihororlovskyi.mova-switch/corrections.jsonl")
  }

  public var isEmpty: Bool {
    queue.sync { !FileManager.default.fileExists(atPath: file.path) }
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
      try? FileManager.default.removeItem(at: file)
      return !FileManager.default.fileExists(atPath: file.path)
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
    // Created private before the words go in; rewriting in place keeps the mode.
    if !files.fileExists(atPath: file.path) {
      files.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
    }
    guard let handle = try? FileHandle(forWritingTo: file) else { return }
    defer { try? handle.close() }
    try? handle.truncate(atOffset: 0)
    try? handle.write(contentsOf: data)
  }
}
