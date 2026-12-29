import Foundation

/// Reads GitHub's "latest release" answer and compares it with the running version.
public enum UpdateCheck {
  public static let endpoint = URL(string: "https://api.github.com/repos/ihororlovskyi/mova-switch/releases/latest")!

  public enum Failure: Error, Equatable, Sendable {
    case offline, limited, response, version
  }

  public enum Result: Equatable, Sendable {
    case current
    case ahead
    /// The tag, always without "v": releases after 0.0.3 have none.
    case available(String)
  }

  private struct Release: Decodable {
    let tag_name: String
    let draft: Bool
    let prerelease: Bool
  }

  public static func result(data: Data, status: Int, url: URL?, installed: AppVersion) throws -> Result {
    guard url == endpoint else { throw Failure.response }
    // GitHub answers 403 or 429 when this network address has used up its requests.
    if status == 403 || status == 429 { throw Failure.limited }
    guard status == 200, let release = try? JSONDecoder().decode(Release.self, from: data),
          !release.draft, !release.prerelease, let latest = AppVersion.parts(of: release.tag_name)
    else { throw Failure.response }
    guard let current = AppVersion.parts(of: installed.number) else { throw Failure.version }
    let tag = latest.map(String.init).joined(separator: ".")
    if current.lexicographicallyPrecedes(latest) { return .available(tag) }
    if latest.lexicographicallyPrecedes(current) { return .ahead }
    // A release candidate is older than the release of the same number.
    return installed.prerelease == nil ? .current : .available(tag)
  }
}
