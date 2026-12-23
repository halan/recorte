import Foundation

package enum RecordingFiles {
  package static func saveUnique(_ file: URL, name: String) throws -> URL {
    for i in 1...1000 {
      let suffix = i == 1 ? "" : " (\(i))"
      let url = file.deletingLastPathComponent().appendingPathComponent(
        String(name.prefix(90)) + suffix + "." + file.pathExtension)
      do {
        try FileManager.default.moveItem(at: file, to: url)
        return url
      } catch CocoaError.fileWriteFileExists { continue }
    }
    throw CocoaError(.fileWriteFileExists)
  }
}

/// Give completed fragments visible names when recording or joining fails,
/// including takes started from Video Editor. Preserve the original error.
package struct RecordingRecovery: LocalizedError {
  let reason: String
  package let urls: [URL]
  package var paths: String { urls.map(\.path).joined(separator: "\n") }
  package var errorDescription: String? { reason }
  package var recoverySuggestion: String? { paths.isEmpty ? nil : paths }

  package init(_ error: Error, files: [URL], name: String) {
    reason = error.localizedDescription
    var seen = Set<URL>()
    urls = files.compactMap { file in
      guard seen.insert(file).inserted,
        let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
      else { return nil }
      guard size > 0 else {
        try? FileManager.default.removeItem(at: file)
        return nil
      }
      return (try? RecordingFiles.saveUnique(file, name: name)) ?? file
    }
  }
}
