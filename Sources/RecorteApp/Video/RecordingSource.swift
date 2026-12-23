import AVFoundation
import AppKit
import ScreenCaptureKit

/// Coordinates from the area picker are global screen points with a top-left origin.
struct RecordingTarget {
  let selection: CGRect
  let display: CGDirectDisplayID
  let window: CGWindowID?
  let mode: RecordingMode
  let camera: Bool
  let microphone: Bool
  let audio: Bool
  let cursor: Bool
  let editablePointer: Bool
  let clicks: Bool
  let duration: Int
  let countdown: Int
  var separateCamera: Bool { camera && mode == .studio }

  init(
    _ selection: CGRect, display: CGDirectDisplayID, window: CGWindowID?, mode: RecordingMode,
    camera: Bool = false, defaults: UserDefaults = .standard, timing: RecordingTiming? = nil
  ) {
    self.selection = selection
    self.display = display
    self.window = window
    self.mode = mode
    self.camera = camera && mode != .gif && window == nil
    microphone = mode != .gif && defaults.bool(forKey: "mic")
    audio = mode != .gif && defaults.bool(forKey: "recordAudio")
    cursor = defaults.object(forKey: "recordCursor") as? Bool ?? true
    if #available(macOS 15, *) {
      editablePointer = mode == .studio && window == nil && cursor && defaults.bool(forKey: "editablePointer")
    } else {
      editablePointer = false
    }
    clicks = defaults.object(forKey: "clicks") as? Bool ?? true
    let timing = timing ?? RecordingTiming(defaults)
    duration = timing.stopAfter
    countdown = timing.countdown
  }

  func localRect(in screen: CGRect) throws -> CGRect {
    guard screen.contains(selection), selection.width >= 4, selection.height >= 4 else {
      throw RecordingFailure.target
    }
    return selection.offsetBy(dx: -screen.minX, dy: -screen.minY)
  }

  static func pixels(_ points: CGSize, scale: CGFloat) -> CGSize {
    guard points.width > 0, points.height > 0, scale > 0 else { return .zero }
    let factor = min(
      scale, 4096 / max(points.width, points.height), 2304 / min(points.width, points.height))
    return CGSize(
      width: max(2, floor(points.width * factor / 2) * 2),
      height: max(2, floor(points.height * factor / 2) * 2))
  }
}

enum RecordingFailure: LocalizedError {
  case target, screen, microphone, empty, timeout
  var errorDescription: String? {
    switch self {
    case .target:
      return L("Select the recording area again. The window or display is no longer available.")
    case .screen:
      return L(
        "Open System Settings → Privacy & Security → Screen & System Audio Recording, then reopen the app."
      )
    case .microphone:
      return L("Allow microphone access in System Settings or turn off the microphone.")
    case .empty:
      return L("No playable video was recorded. Check screen recording access and try again.")
    case .timeout: return L("The recorder did not respond. Please try again.")
    }
  }
}

@MainActor protocol RecordingSource: AnyObject {
  func start(_ target: RecordingTarget, to url: URL) async throws
  func stop() async throws
}

@available(macOS 15.0, *)
@MainActor
final class NativeRecordingSource: NSObject, RecordingSource, SCRecordingOutputDelegate,
  SCStreamDelegate
{
  weak var session: RecordingSession?
  private var stream: SCStream?
  private var output: SCRecordingOutput?
  init(session: RecordingSession) { self.session = session }

  func start(_ target: RecordingTarget, to url: URL) async throws {
    let content: SCShareableContent
    if let id = target.window, NSApp.window(withWindowNumber: Int(id)) != nil {
      content = try await SCShareableContent.currentProcess
    } else {
      content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: true)
    }
    try Task.checkCancellation()
    guard let display = content.displays.first(where: { $0.displayID == target.display }) else {
      throw RecordingFailure.target
    }
    let config = SCStreamConfiguration()
    let filter: SCContentFilter
    let area: CGSize
    if let id = target.window {
      guard let window = content.windows.first(where: { $0.windowID == id }) else {
        throw RecordingFailure.target
      }
      filter = SCContentFilter(desktopIndependentWindow: window)
      config.ignoreShadowsSingleWindow = true
      // The process-only inventory can redact window geometry to a zero rect.
      // Use the selected point size even while the window is animating.
      area = target.selection.size
      config.scalesToFit = true
    } else {
      let shadeID = session?.shade.panels[target.display].map { CGWindowID($0.windowNumber) }
      let barID = session?.bar.panel.map { CGWindowID($0.windowNumber) }
      let cameraID = target.separateCamera ? session?.previewWindowID : nil
      let excluded = content.windows.filter {
        $0.windowID == shadeID || $0.windowID == barID || $0.windowID == cameraID
      }
      // If the system inventory did not include the preview, hide it before capturing.
      if target.separateCamera && !excluded.contains(where: { $0.windowID == cameraID }) {
        session?.hideCameraWindow()
      }
      if !excluded.contains(where: { $0.windowID == barID }) {
        session?.bar.allowInside = false
        if let frame = session?.shade.currentFrame { session?.bar.position(frame) }
      }
      filter = SCContentFilter(display: display, excludingWindows: excluded)
      config.sourceRect = try target.localRect(in: display.frame)
      area = target.selection.size
    }
    let displayScale =
      NSScreen.screens.first {
        ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
          == target.display
      }?.backingScaleFactor ?? 1
    let pixels = RecordingTarget.pixels(area, scale: displayScale)
    config.width = Int(pixels.width)
    config.height = Int(pixels.height)
    config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
    config.showsCursor = target.cursor && !target.editablePointer
    config.showMouseClicks = target.clicks
    config.captureMicrophone = target.microphone
    config.capturesAudio = target.audio
    config.excludesCurrentProcessAudio = true
    let settings = SCRecordingOutputConfiguration()
    settings.outputURL = url
    settings.videoCodecType = .h264
    settings.outputFileType = .mp4
    let output = SCRecordingOutput(configuration: settings, delegate: self)
    let stream = SCStream(filter: filter, configuration: config, delegate: self)
    self.output = output
    self.stream = stream
    try stream.addRecordingOutput(output)
    try await stream.startCapture()
  }
  func stop() async throws { try await stream?.stopCapture() }
  nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
    Task { @MainActor in
      guard let session = self.session, session.owns(self) else { return }
      session.started()
    }
  }
  nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
    Task { @MainActor in
      guard let session = self.session, session.owns(self) else { return }
      session.finished()
    }
  }
  nonisolated func recordingOutput(
    _ recordingOutput: SCRecordingOutput, didFailWithError error: Error
  ) {
    Task { @MainActor in
      guard let session = self.session, session.owns(self) else { return }
      session.failed(error)
    }
  }
  nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
    Task { @MainActor in
      guard let session = self.session, session.owns(self) else { return }
      session.failed(error)
    }
  }
}

/// macOS 14 does not provide SCRecordingOutput. Keep the system movie recorder as a fallback.
@MainActor final class LegacyRecordingSource: RecordingSource {
  weak var session: RecordingSession?
  private let process = Process()
  init(session: RecordingSession) { self.session = session }
  func start(_ target: RecordingTarget, to url: URL) async throws {
    let r = target.selection
    var args = [
      "-v", "-T0",
      "-R" + [r.minX, r.minY, r.width, r.height].map { String(Int($0)) }.joined(separator: ","),
    ]
    if target.microphone { args.append("-g") }
    if target.clicks { args.append("-k") }
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    process.arguments = args + [url.path]
    process.terminationHandler = { [weak self] _ in
      Task { @MainActor in self?.session?.finished() }
    }
    try process.run()
    session?.started()
  }
  func stop() async throws { if process.isRunning { process.interrupt() } }
}
