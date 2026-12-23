import AVFoundation
import Testing

@testable import RecorteApp

private let encoder = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"]
  .first(where: FileManager.default.isExecutableFile(atPath:))

@Test(.enabled(if: encoder != nil))
func pausedRecordingKeepsOneVideoAndBothAudioTracksAcrossTheJoin() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  var parts: [URL] = []
  for (color, frequency) in [("blue", 440), ("green", 880)] {
    let movie = folder.appendingPathComponent(color + ".mp4")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: try #require(encoder))
    process.arguments = [
      "-nostdin", "-v", "error", "-f", "lavfi", "-i", "color=c=\(color):s=320x240:r=30:d=1.5",
      "-f", "lavfi", "-i", "sine=frequency=\(frequency):duration=1.5",
      "-f", "lavfi", "-i", "sine=frequency=1200:duration=1.5",
      "-map", "0:v", "-map", "1:a", "-map", "2:a", "-c:v", "libx264", "-c:a", "aac", movie.path,
    ]
    try process.run()
    process.waitUntilExit()
    try #require(process.terminationStatus == 0)
    parts.append(movie)
  }
  let joined = try await RecordingParts.join(parts)
  let asset = AVURLAsset(url: joined)
  let video = try await asset.loadTracks(withMediaType: .video)
  let audio = try await asset.loadTracks(withMediaType: .audio)
  #expect(video.count == 1)
  #expect(audio.count == 2)
  for track in video + audio {
    let range = try await track.load(.timeRange)
    #expect(abs(range.duration.seconds - 3) < 0.06)
  }
}
