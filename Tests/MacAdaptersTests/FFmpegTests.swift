import CoreGraphics
import Foundation
import MacAdapters
import Testing
import VideoStudio

@Test func videoTrimAndAudio() {
  let file = URL(fileURLWithPath: "/tmp/a clip.mov")
  var settings = RenderSettings(start: 2, end: 7, speed: 1.5)
  let args = settings.ffmpegArguments(file, file.appendingPathExtension("mp4"))
  #expect(Array(args[4...9]) == ["-ss", "2.0", "-t", "5.0", "-i", file.path])
  #expect(args.contains("atempo=1.5"))
  settings.mute = true
  #expect(settings.ffmpegArguments(file, file).contains("-an"))
}

@Test func gifUsesPaletteAndNoSound() {
  let file = URL(fileURLWithPath: "/tmp/clip.mov")
  let args = RenderSettings(end: 3, gif: true, fps: 12).ffmpegArguments(
    file, file.appendingPathExtension("gif"))
  #expect(args.contains { $0.contains("fps=12") && $0.contains("palettegen") })
  #expect(args.contains("-an") && !args.contains("-af"))
}

@Test func studioExportUsesZoomAndFrame() {
  var settings = RenderSettings(start: 1, end: 5, background: true)
  _ = settings.addZoom(at: 2)
  let input = URL(fileURLWithPath: "/tmp/Clip.mov")
  let args = settings.ffmpegArguments(
    input, input.appendingPathExtension("mp4"), pixels: CGSize(width: 640, height: 360))
  #expect(args.contains { $0.contains("zoompan=") && $0.contains("pad=iw+96") })
}

@Test func studioKeepsOldProjectsAndSeparateFrameRates() throws {
  let url = URL(fileURLWithPath: "/tmp/movie.mov")
  let original = try JSONEncoder().encode(RenderSettings(end: 3))
  var settings = try JSONDecoder().decode(RenderSettings.self, from: original)
  #expect(settings.videoFPS == nil)
  settings.videoFPS = 24
  #expect(settings.valid(for: 4))
  #expect(settings.ffmpegArguments(url, url).contains { $0.contains("fps=24") })
  settings.gif = true
  let args = settings.ffmpegArguments(url, url)
  #expect(args.contains { $0.contains("fps=15") })
  #expect(!args.contains { $0.contains("fps=24") })
  settings.videoFPS = 99
  #expect(!settings.valid(for: 4))
}
