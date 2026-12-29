import Foundation

/// The version of the running build, read from the keys the build script stamps into Info.plist.
/// A missing or malformed key hides its part; nothing is invented.
public struct AppVersion: Equatable, Sendable {
  public let number: String
  public let build: String?
  public let prerelease: String?
  public let commit: String?
  public let buildDate: String?

  public init(info: [String: Any]) {
    func text(_ key: String) -> String? {
      let value = (info[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      return value?.isEmpty == false ? value : nil
    }
    number = text("CFBundleShortVersionString") ?? ""
    build = text("CFBundleVersion")
    prerelease = text("AppPrerelease")
    commit = text("AppCommit")
    buildDate = text("AppBuildDate")
  }

  /// "0.0.2" or "0.0.2-rc1".
  public var full: String {
    prerelease.map { number + "-" + $0 } ?? number
  }

  /// Tells one build from another, to act once after an install or update.
  public var buildID: String {
    [full, build ?? "", commit ?? ""].joined(separator: " ")
  }

  /// "Version v0.0.2-rc1 (abc1234)".
  public var line: String? {
    guard !number.isEmpty else { return nil }
    return "Version v" + full + (commit.map { " (\($0))" } ?? "")
  }

  /// "Released 24 Dec 2026".
  public var releaseLine: String? {
    guard let buildDate else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.isLenient = false
    formatter.dateFormat = "yyyy-MM-dd"
    guard let date = formatter.date(from: buildDate), formatter.string(from: date) == buildDate else { return nil }
    formatter.dateFormat = "dd MMM yyyy"
    return "Released " + formatter.string(from: date)
  }

  /// The three numbers of "0.0.2" or "v0.0.2"; nil for anything else.
  public static func parts(of tag: String) -> [Int]? {
    let number = tag.hasPrefix("v") ? tag.dropFirst() : tag[...]
    let fields = number.split(separator: ".", omittingEmptySubsequences: false)
    let values = fields.compactMap { field -> Int? in
      guard let value = Int(field), value >= 0, String(value) == field else { return nil }
      return value
    }
    return fields.count == 3 && values.count == 3 ? values : nil
  }
}
