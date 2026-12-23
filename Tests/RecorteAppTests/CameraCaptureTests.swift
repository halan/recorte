import AppKit
import AVFoundation
import MacAdapters
import Testing
import VideoStudio
@testable import RecorteApp

@Test func recordingTimersCanBeDisabledForOneTakeWithoutRewritingDefaults() throws {
  let key = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: key))
  defer { defaults.removePersistentDomain(forName: key) }
  defaults.set(3, forKey: "recordCountdown")
  defaults.set(true, forKey: CaptureTimer.enabledKey)
  defaults.set(7, forKey: CaptureTimer.secondsKey)
  let options = RecordingTiming(defaults)
  #expect(options.countdown == 7)
  options.toggle()
  options.stopAfter = 30
  let target = RecordingTarget(
    .zero, display: 1, window: nil, mode: .video, defaults: defaults, timing: options)
  #expect(target.countdown == 0 && target.duration == 30)
  let next = RecordingTiming(defaults)
  #expect(next.stopAfter == 0 && next.countdown == 7)
  defaults.set(60, forKey: RecordingTiming.stopKey)
  #expect(RecordingTiming(defaults).stopAfter == 60)
  options.toggle()
  #expect(options.countdown == 7)
}

@Test func onlyCameraRecordingsInTheEditorKeepSeparateSources() {
  func separate(_ mode: RecordingMode, window: CGWindowID? = nil, camera: Bool = true) -> Bool {
    RecordingTarget(.zero, display: 1, window: window, mode: mode, camera: camera).separateCamera
  }
  #expect(separate(.studio))
  #expect(!separate(.studio, window: 12))
  #expect(!separate(.studio, camera: false))
  #expect(!separate(.gif))
  #expect(!separate(.video))
}

@Test(arguments: [1, 2]) @MainActor func cameraPortraitIsClippedAtThePixelLevel(scale: Int) throws {
  func bitmap(_ width: Int, _ height: Int) throws -> CGContext {
    try #require(
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ))
  }
  let source = try bitmap(240, 100)
  source.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
  source.fill(CGRect(x: 0, y: 0, width: 240, height: 100))
  source.setFillColor(CGColor(red: 0, green: 1, blue: 0, alpha: 1))
  source.fill(CGRect(x: 70, y: 0, width: 100, height: 100))
  let size = 128 * scale
  let buffer = try bitmap(size, size)
  let image = try #require(source.makeImage())
  buffer.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
  CameraPortrait.draw(image, in: CGRect(x: 0, y: 0, width: 128, height: 128), context: buffer)
  let data = try #require(buffer.data?.assumingMemoryBound(to: UInt8.self))
  func channel(_ x: Int, _ y: Int, _ n: Int) -> UInt8 { data[(x + y * size) * scale * 4 + n] }
  for x in [15, 112] {
    for y in [15, 112] {
      #expect(channel(x, y, 3) == 0)
    }
  }
  #expect(channel(64, 64, 1) > 240 && channel(64, 64, 3) == 255)
  #expect(channel(22, 64, 1) > 240)
  // Sample one point inside each edge of the green camera crop.
  // A white outline introduces red and blue even when the center stays green.
  for (x, y) in [(15, 64), (112, 64), (64, 15), (64, 112)] {
    #expect(channel(x, y, 1) > 240)
    #expect(channel(x, y, 0) < 12 && channel(x, y, 2) < 12)
  }
  #expect(channel(64, 116, 3) > 0 && channel(64, 116, 3) < 128)
  #expect(channel(64, 116, 1) == 0)
}

/// Send actual capture buffers through the writer without opening hardware.
private func sampleMovie(_ file: URL, frames: Int, color: UInt32) async throws {
  let feed = CameraFrames()
  feed.startMovie(file)
  try feed.queue.sync {
    for index in 0..<frames {
      var buffer: CVPixelBuffer?
      CVPixelBufferCreate(nil, 192, 108, kCVPixelFormatType_32BGRA, nil, &buffer)
      let pixels = try #require(buffer)
      CVPixelBufferLockBaseAddress(pixels, [])
      let data = try #require(CVPixelBufferGetBaseAddress(pixels)?.assumingMemoryBound(to: UInt32.self))
      data.update(repeating: color, count: CVPixelBufferGetDataSize(pixels) / 4)
      CVPixelBufferUnlockBaseAddress(pixels, [])
      var format: CMVideoFormatDescription?
      CMVideoFormatDescriptionCreateForImageBuffer(
        allocator: nil, imageBuffer: pixels, formatDescriptionOut: &format)
      var timing = CMSampleTimingInfo(
        duration: CMTime(value: 1, timescale: 24),
        presentationTimeStamp: CMTime(value: Int64(index + 240), timescale: 24), decodeTimeStamp: .invalid)
      var sample: CMSampleBuffer?
      CMSampleBufferCreateReadyWithImageBuffer(
        allocator: nil, imageBuffer: pixels,
        formatDescription: try #require(format), sampleTiming: &timing, sampleBufferOut: &sample)
      feed.consume(try #require(sample))
    }
  }
  try await feed.finishMovie()
}

@Test func separateCameraProjectReopensAfterPauseWithOriginalScreenAndCamera() async throws {
  let fm = FileManager.default
  let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: folder) }
  let screens = [0, 1].map { folder.appendingPathComponent("display-\($0).mov") }
  let cameras = [0, 1].map { folder.appendingPathComponent("webcam-\($0).mov") }
  for i in 0...1 {
    try await sampleMovie(screens[i], frames: 16, color: 0xFF0000FF)
    try await sampleMovie(cameras[i], frames: i == 0 ? 14 : 18, color: i == 0 ? 0xFFFF0000 : 0xFF00FF00)
  }
  let click = try #require(
    MovieClick(
      time: 0.25, point: CGPoint(x: 40, y: 30),
      bounds: CGRect(x: 0, y: 0, width: 192, height: 108)))
  var pointer = PointerTrack()
  pointer.samples = [.init(0.1, CGPoint(x: 0.5, y: 0.5))]
  let files = try await CameraProject.publish(
    screens: screens, cameras: cameras, name: "Lesson",
    corner: .topLeft, clicks: [click], pointer: pointer)
  let (source, settings) = try MovieProjectStore.load(files.project)
  let overlay = try #require(settings?.overlay)
  #expect(source == files.screen && source != overlay.url)
  #expect(overlay.corner == .topLeft)
  #expect(settings?.clicks == [click] && settings?.cues.count == 1)
  #expect(settings?.pointer == pointer)
  #expect(try !String(contentsOf: files.project, encoding: .utf8).contains(folder.path))
  let display = AVURLAsset(url: source)
  let camera = AVURLAsset(url: overlay.url)
  let duration = try await display.load(.duration).seconds
  let cameraDuration = try await camera.load(.duration).seconds
  #expect(abs(cameraDuration - duration) < 0.05)
  #expect(try await camera.loadTracks(withMediaType: .audio).isEmpty)
  #expect(
    try await camera.loadTracks(withMediaType: .video).first?.load(.naturalSize)
      == CGSize(width: 192, height: 108))
  func pixel(_ asset: AVAsset, time: Double) async throws -> NSColor {
    let generator = AVAssetImageGenerator(asset: asset)
    generator.requestedTimeToleranceAfter = .zero
    generator.requestedTimeToleranceBefore = .zero
    let image = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
    return try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 2, y: 2)?.usingColorSpace(.deviceRGB))
  }
  #expect(try await pixel(display, time: 0.2).blueComponent > 0.8)
  #expect(try await pixel(camera, time: 0.2).redComponent > 0.8)
  #expect(try await pixel(camera, time: duration * 0.75).greenComponent > 0.8)
  var edit = try #require(settings)
  edit.overlay = nil
  try MovieProjectStore.save(edit, source: source, to: files.project)
  let reopened = try MovieProjectStore.load(files.project).settings
  #expect(reopened?.overlay == nil && reopened?.cues == settings?.cues)
  #expect(reopened?.pointer == pointer)
  #expect(fm.fileExists(atPath: overlay.url.path))
}
