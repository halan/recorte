import AVFoundation
import MacAdapters
import VideoStudio

/// Publish an editable recording as a self-contained folder. Originals stay
/// recoverable until both videos and their relative project references exist.
enum CameraProject {
  static func publish(
    screens: [URL], cameras: [URL], name: String, corner: VideoOverlay.Corner,
    clicks: [MovieClick], pointer: PointerTrack?
  ) async throws -> (screen: URL, project: URL) {
    let manager = FileManager.default
    let screen = try await RecordingParts.join(screens)
    defer { if !screens.contains(screen) { try? manager.removeItem(at: screen) } }
    let camera = try await RecordingParts.join(cameras, matching: screens)
    defer { if !cameras.contains(camera) { try? manager.removeItem(at: camera) } }
    let length = try await AVURLAsset(url: screen).load(.duration).seconds
    guard length.isFinite, length > 0 else { throw RecordingFailure.empty }
    let parent = screen.deletingLastPathComponent()
    let folder = try createFolder(parent, name: name)
    do {
      let movie = folder.appendingPathComponent("Screen").appendingPathExtension(screen.pathExtension)
      let companion = folder.appendingPathComponent("Camera.mov")
      let project = folder.appendingPathComponent(folder.lastPathComponent + ".recortevideo")
      try manager.copyItem(at: screen, to: movie)
      try manager.copyItem(at: camera, to: companion)
      var settings = RenderSettings(end: length)
      var overlay = VideoOverlay(url: companion, start: 0, duration: length)
      overlay.corner = corner
      settings.overlay = overlay
      settings.addClickZooms(clicks)
      if var pointer {
        pointer.samples.removeAll { $0.time > length }
        settings.pointer = pointer
      }
      let defaults = UserDefaults.standard
      settings.videoFPS = defaults.integer(forKey: "studioFPS")
      settings.fps = defaults.object(forKey: "studioGIF") as? Int ?? 15
      settings.width = defaults.integer(forKey: "studioWidth")
      settings.mute = defaults.bool(forKey: "studioMute")
      guard settings.valid(for: length) else { throw RecordingFailure.empty }
      try MovieProjectStore.save(settings, source: movie, to: project)
      for file in screens + cameras { try? manager.removeItem(at: file) }
      return (movie, project)
    } catch {
      try? manager.removeItem(at: folder)
      throw error
    }
  }

  private static func createFolder(_ parent: URL, name: String) throws -> URL {
    for ordinal in 1...1000 {
      let suffix = ordinal == 1 ? "" : " (\(ordinal))"
      let folder = parent.appendingPathComponent(String(name.prefix(90)) + suffix, isDirectory: true)
      do {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
      } catch CocoaError.fileWriteFileExists { continue }
    }
    throw CocoaError(.fileWriteFileExists)
  }
}
