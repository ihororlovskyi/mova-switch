import Foundation

/// A file with the user's words, readable by the user only and replaced as a whole.
struct PrivateFile: Sendable {
  let url: URL
  /// The next content while it is being written; it stays behind when a write is cut off.
  var draft: URL { url.appendingPathExtension("new") }

  /// True only when nothing is on disk for certain: a file that cannot be looked at counts as there.
  var isAbsent: Bool {
    [url, draft].allSatisfy { url in
      do {
        _ = try FileManager.default.attributesOfItem(atPath: url.path)
        return false
      } catch {
        return (error as? CocoaError)?.code == .fileReadNoSuchFile
      }
    }
  }

  /// Empty when there is no file yet; nil when the file cannot be read.
  func read() -> Data? {
    do {
      return try Data(contentsOf: url)
    } catch {
      return (error as? CocoaError)?.code == .fileReadNoSuchFile ? Data() : nil
    }
  }

  /// False when the earlier content stayed.
  @discardableResult
  func write(_ data: Data) -> Bool {
    let files = FileManager.default
    let folder = url.deletingLastPathComponent()
    try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    // The new content goes into a private file beside the old one and replaces it in one
    // step, so a failed or interrupted write keeps the earlier content.
    defer { try? files.removeItem(at: draft) }
    guard files.createFile(atPath: draft.path, contents: nil, attributes: [.posixPermissions: 0o600]),
          let handle = try? FileHandle(forWritingTo: draft) else { return false }
    do {
      try handle.write(contentsOf: data)
      try handle.close()
    } catch {
      return false
    }
    return rename(draft.path, url.path) == 0
  }

  /// False when the file could not be removed.
  func remove() -> Bool {
    // The draft too: it holds words. Only "there is no such file" counts as removed.
    [url, draft].map { url in
      do {
        try FileManager.default.removeItem(at: url)
        return true
      } catch {
        return (error as? CocoaError)?.code == .fileNoSuchFile
      }
    }.allSatisfy { $0 }
  }
}
