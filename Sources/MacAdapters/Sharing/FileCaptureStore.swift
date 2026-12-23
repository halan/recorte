import Foundation
import Sharing

/// A single-use local handoff. The client must already have the unpredictable token.
package struct FileCaptureStore: CaptureTokenStore {
  package let directory: URL

  package init(
    directory: URL = FileManager.default.temporaryDirectory
      .appendingPathComponent("RecorteShares", isDirectory: true)
  ) {
    self.directory = directory
  }

  private let files = FileManager.default
  private func url(_ token: String) -> URL? {
    guard CaptureToken.isValid(token) else { return nil }
    return directory.appendingPathComponent(token)
  }
  package func revoke(_ token: String) {
    if let path = url(token) { try? files.removeItem(at: path) }
  }
  private func valid(_ path: URL) -> Bool {
    guard
      let values = try? path.resourceValues(forKeys: [
        .contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey,
      ]),
      values.isRegularFile == true, values.isSymbolicLink != true,
      let date = values.contentModificationDate
    else { return false }
    return (0..<CaptureToken.lifetime).contains(-date.timeIntervalSinceNow)
  }
  package func clean() {
    for name in (try? files.contentsOfDirectory(atPath: directory.path)) ?? [] {
      let claimed = name.hasPrefix(".")
      let token = claimed ? String(name.dropFirst()) : name
      guard CaptureToken.isValid(token) else { continue }
      let file = directory.appendingPathComponent(name)
      guard
        let info = try? file.resourceValues(forKeys: [
          .contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey,
        ]), info.isRegularFile == true, info.isSymbolicLink != true,
        let modified = info.contentModificationDate
      else { continue }
      // Atomic moves preserve mtime. Allow an entire extra lifetime for a
      // reader that claimed a file immediately before its original expiry.
      let lifetime = CaptureToken.lifetime * (claimed ? 2 : 1)
      if -modified.timeIntervalSinceNow >= lifetime { try? files.removeItem(at: file) }
    }
  }
  package func share(_ png: Data) throws -> String {
    try files.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    clean()
    let token = UUID().uuidString
    try png.write(to: url(token)!, options: .atomic)
    return token
  }
  package func consume(_ token: String) -> Data? {
    guard let path = url(token), valid(path) else {
      revoke(token)
      return nil
    }
    let claimed = directory.appendingPathComponent("." + UUID().uuidString)
    do {
      try files.moveItem(at: path, to: claimed)
      defer { try? files.removeItem(at: claimed) }
      return try Data(contentsOf: claimed)
    } catch { return nil }
  }
}
