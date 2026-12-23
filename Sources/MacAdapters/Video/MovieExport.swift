import CoreGraphics
import Foundation
import VideoStudio

/// FFmpeg writes beside the destination so a failed or cancelled render cannot replace it.
package final class MovieExport {
  package enum Failure: Error { case sameFile, interrupted }
  private let encoder: URL
  private let process = Process()

  package init?(candidates: [String] = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"]) {
    guard let path = candidates.first(where: FileManager.default.isExecutableFile(atPath:)) else {
      return nil
    }
    encoder = URL(fileURLWithPath: path)
  }

  package func start(
    source: URL, destination: URL, settings: RenderSettings, pixels: CGSize, rate: Double,
    completion: @escaping @MainActor @Sendable (Result<URL, Error>) -> Void
  ) throws {
    guard
      settings.overlay?.url.standardizedFileURL.resolvingSymlinksInPath()
        != destination.standardizedFileURL.resolvingSymlinksInPath(),
      source.standardizedFileURL.resolvingSymlinksInPath()
        != destination.standardizedFileURL.resolvingSymlinksInPath()
    else { throw Failure.sameFile }
    let temp = destination.deletingLastPathComponent().appendingPathComponent(
      "." + UUID().uuidString + "." + destination.pathExtension)
    let frame = try settings.writeFrame(beside: temp, pixels: pixels)
    let directory: URL?
    do {
      directory =
        settings.pointer?.visible == true
        ? try settings.pointer?.writeLayer(settings: settings, pixels: pixels, rate: rate) : nil
    } catch {
      if let frame { try? FileManager.default.removeItem(at: frame) }
      throw error
    }
    process.currentDirectoryURL = directory
    process.executableURL = encoder
    process.arguments = settings.ffmpegArguments(
      source, temp, pixels: pixels, rate: rate, frame: frame)
    process.terminationHandler = { process in
      if let directory { try? FileManager.default.removeItem(at: directory) }
      if let frame { try? FileManager.default.removeItem(at: frame) }
      let result = Result {
        defer { try? FileManager.default.removeItem(at: temp) }
        guard process.terminationStatus == 0 else { throw Failure.interrupted }
        if FileManager.default.fileExists(atPath: destination.path) {
          _ = try FileManager.default.replaceItemAt(destination, withItemAt: temp)
        } else {
          try FileManager.default.moveItem(at: temp, to: destination)
        }
        return destination
      }
      Task { @MainActor in completion(result) }
    }
    do {
      try process.run()
    } catch {
      if let directory { try? FileManager.default.removeItem(at: directory) }
      if let frame { try? FileManager.default.removeItem(at: frame) }
      throw error
    }
  }

  package func cancel() {
    if process.isRunning { process.terminate() }
  }
}
