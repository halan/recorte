import Foundation

package struct MovieProject: Codable {
  package let filename: String
  package let settings: RenderSettings

  package init(filename: String, settings: RenderSettings) {
    self.filename = filename
    self.settings = settings
  }

  package func movie(beside project: URL) throws -> URL {
    guard !filename.isEmpty, !filename.contains("/"), filename != ".", filename != "..",
      ["mov", "mp4", "m4v"].contains((filename as NSString).pathExtension.lowercased())
    else { throw CocoaError(.fileReadCorruptFile) }
    return project.deletingLastPathComponent().appendingPathComponent(filename)
  }
}
