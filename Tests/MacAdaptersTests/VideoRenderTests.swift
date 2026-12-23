import CoreGraphics
import Foundation
import MacAdapters
import Testing
import VideoStudio

private let encoders = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"]

private func ffmpeg(_ path: String, _ arguments: [String]) throws -> Data {
  let process = Process()
  let pipe = Pipe()
  process.executableURL = URL(fileURLWithPath: path)
  process.arguments = ["-nostdin", "-v", "error"] + arguments
  process.standardOutput = pipe
  try process.run()
  let data = pipe.fileHandleForReading.readDataToEndOfFile()
  process.waitUntilExit()
  try #require(process.terminationStatus == 0)
  return data
}

@Test(
  .enabled(if: encoders.contains(where: FileManager.default.isExecutableFile(atPath:))),
  arguments: [false, true])
@MainActor func videoExportCompositesFrameAndClick(gif: Bool) async throws {
  let executable = try #require(
    encoders.first(where: FileManager.default.isExecutableFile(atPath:)))
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  let source = dir.appendingPathComponent("clip.mov")
  let destination = dir.appendingPathComponent(gif ? "out.gif" : "out.mp4")
  _ = try ffmpeg(
    executable,
    [
      "-f", "lavfi", "-i", "color=c=red:s=320x180:r=24:d=1",
      "-f", "lavfi", "-i", "sine=d=1", "-c:v", "libx264", "-c:a", "aac", source.path,
    ])
  let bounds = CGRect(x: 0, y: 0, width: 320, height: 180)
  var edit = RenderSettings(end: 1, gif: gif, background: true)
  let camera = dir.appendingPathComponent("camera.mov")
  _ = try ffmpeg(executable, ["-f", "lavfi", "-i", "color=c=blue:s=120x160:r=24:d=0.5", camera.path])
  edit.overlay = VideoOverlay(url: camera, start: 0.25, duration: 0.5)
  edit.overlay?.move(to: CGPoint(x: 0, y: 1), at: 0, motion: .linear)
  edit.overlay?.move(to: CGPoint(x: 1, y: 1), at: 0.25, motion: .hold)
  edit.overlay?.move(to: CGPoint(x: 0, y: 1), at: 0.45)
  edit.padding = 24
  edit.shadow = true
  edit.cornerRadius = 32
  edit.color = "132635"
  edit.highlightClicks = true
  var pointer = PointerTrack()
  pointer.samples = [.init(0, nil), .init(0.3, CGPoint(x: 0.6, y: 0.4))]
  edit.pointer = pointer
  let click = try #require(MovieClick(time: 0.25, point: CGPoint(x: 160, y: 90), bounds: bounds))
  edit.addClickZooms([click])
  let cue = try #require(edit.cues.first)
  edit.setZoomAmount(cue.id, amount: 2)
  edit.setTransition(cue.id, .quick)
  let job = try #require(MovieExport())
  let result: URL = try await withCheckedThrowingContinuation { continuation in
    do {
      try job.start(
        source: source, destination: destination, settings: edit, pixels: bounds.size, rate: 24
      ) {
        continuation.resume(with: $0)
      }
    } catch { continuation.resume(throwing: error) }
  }
  let data = try ffmpeg(
    executable,
    [
      "-i", result.path, "-ss", "0.5", "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24",
      "pipe:1",
    ])
  try #require(data.count == 368 * 228 * 3)
  func pixel(_ x: Int, _ y: Int) -> (red: UInt8, green: UInt8, blue: UInt8) {
    let i = (y * 368 + x) * 3
    return (data[i], data[i + 1], data[i + 2])
  }
  // After the 2x zoom the black cursor moves to (248,78) plus the inset inside its outline.
  #expect(pixel(261, 101).red < 100)
  #expect(pixel(317, 177).blue > 180)
  // Neither the blue camera nor the red screen contributes green at the seam.
  for x in [295...298, 336...339] {
    #expect(x.allSatisfy { pixel($0, 177).green < 75 })
  }
  #expect(pixel(298, 158).red > 180)
  // The pixel just beneath the circle is shaded. The screen remains visible
  // outside the shadow, including the corners of the camera's square bounds.
  if !gif {
    // At 0.375 s the camera has covered half its horizontal travel.
    // At 0.625 s it holds the right edge until the next key.
    for (time, center) in [("0.375", 184), ("0.625", 317)] {
      let frame = try ffmpeg(
        executable,
        [
          "-i", result.path, "-ss", time, "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1",
        ])
      try #require(frame.count == data.count)
      #expect(frame[(177 * 368 + center) * 3 + 2] > 180)
    }
    let shaded = pixel(317, 199)
    #expect(shaded.red > 100 && Int(shaded.red) + 10 < Int(pixel(317, 153).red))
    #expect(shaded.blue < 50)
  }
  #expect(pixel(26, 26).red < 80)
  #expect(pixel(184, 114).red > 200)
  #expect(pixel(184, 114).green < 60)
  #expect((136...141).contains { pixel($0, 114).green > 130 })
  #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).count == 3)
}

@Test func cameraProjectKeepsOneLocalCompanion() throws {
  let fm = FileManager.default
  let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let folder = dir.appendingPathComponent("project")
  try fm.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: dir) }
  let movie = folder.appendingPathComponent("source.mov")
  let project = folder.appendingPathComponent("test.recortevideo")
  let clip = dir.appendingPathComponent("private.mov")
  try Data([1, 2, 3]).write(to: clip)
  var edit = RenderSettings(end: 10)
  edit.overlay = VideoOverlay(url: clip, start: 2, duration: 3)
  for _ in 0..<2 { try MovieProjectStore.save(edit, source: movie, to: project) }
  #expect(try fm.contentsOfDirectory(atPath: folder.path).count == 2)
  let loaded = try #require(MovieProjectStore.load(project).settings?.overlay)
  #expect(loaded.start == 2 && loaded.url.deletingLastPathComponent().path == folder.path)
  #expect(!String(decoding: try Data(contentsOf: project), as: UTF8.self).contains(clip.path))
  try fm.removeItem(at: loaded.url)
  try fm.createSymbolicLink(at: loaded.url, withDestinationURL: clip)
  #expect(throws: MovieProjectStore.Failure.self) { try MovieProjectStore.load(project) }
}

@Test func cameraProjectAcceptsTwoPathsToTheSameFolder() throws {
  let fm = FileManager.default
  let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  let folder = dir.appendingPathComponent("real")
  try fm.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: dir) }
  let alias = dir.appendingPathComponent("alias")
  try fm.createSymbolicLink(at: alias, withDestinationURL: folder)
  let source = alias.appendingPathComponent("lesson.mov")
  try Data([1]).write(to: source)
  let project = folder.appendingPathComponent("lesson.recortevideo")
  try MovieProjectStore.save(RenderSettings(end: 1), source: source, to: project)
  #expect(try MovieProjectStore.load(project).source.lastPathComponent == "lesson.mov")
}
