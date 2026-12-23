import Foundation
import VideoStudio

package enum MovieProjectStore {
  package enum Failure: Error { case invalidLocation }

  package static func load(_ url: URL) throws -> (source: URL, settings: RenderSettings?) {
    guard url.pathExtension.lowercased() == "recortevideo" else { return (url, nil) }
    let document = try JSONDecoder().decode(MovieProject.self, from: Data(contentsOf: url))
    var settings = document.settings
    if let file = settings.overlay?.file {
      let companion = MovieProject(filename: file, settings: settings)
      let path = try companion.movie(beside: url)
      guard
        path.resolvingSymlinksInPath().deletingLastPathComponent().path
          == url.resolvingSymlinksInPath().deletingLastPathComponent().path,
        FileManager.default.isReadableFile(atPath: path.path)
      else { throw Failure.invalidLocation }
      settings.overlay?.file = path.path
    }
    return (try document.movie(beside: url), settings)
  }

  package static func save(_ settings: RenderSettings, source: URL, to url: URL) throws {
    let movie = source.standardizedFileURL
    let project = url.standardizedFileURL
    let folder = project.deletingLastPathComponent().resolvingSymlinksInPath()
    guard folder.path == movie.deletingLastPathComponent().resolvingSymlinksInPath().path,
      project.pathExtension.lowercased() == "recortevideo",
      project.resolvingSymlinksInPath() != movie.resolvingSymlinksInPath()
    else {
      throw Failure.invalidLocation
    }
    var copied: URL?
    var settings = settings
    if let clip = settings.overlay?.url {
      var companion = clip
      if clip.standardizedFileURL.deletingLastPathComponent().resolvingSymlinksInPath().path != folder.path {
        if let previous = try? load(project).settings?.overlay?.url,
          FileManager.default.contentsEqual(atPath: previous.path, andPath: clip.path)
        {
          companion = previous
        } else {
          companion = folder.appendingPathComponent("Overlay-" + UUID().uuidString)
            .appendingPathExtension(clip.pathExtension)
          try FileManager.default.copyItem(at: clip, to: companion)
          copied = companion
        }
      }
      settings.overlay?.file = companion.lastPathComponent
    }
    let document = MovieProject(filename: source.lastPathComponent, settings: settings)
    do {
      let data = try JSONEncoder().encode(document)
      try data.write(to: url, options: .atomic)
    } catch {
      if let copied { try? FileManager.default.removeItem(at: copied) }
      throw error
    }
  }
}
