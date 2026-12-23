#if DEBUG
  import AppKit
  import MacAdapters
  import SwiftUI
  @testable import RecorteApp

  @MainActor func verifyRecordingOverlay() {
    let frame = CGRect(x: 0, y: 0, width: 800, height: 620)
    let window = RegionWindow(
      contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let view = RegionView(frame: frame)
    window.contentView = view
    window.backgroundColor = NSColor(srgbRed: 0.24, green: 0.38, blue: 0.64, alpha: 1)
    var action: RecordingMode?
    view.recordAction = { action = $0 }
    func mouse(_ kind: NSEvent.EventType, _ p: CGPoint) -> NSEvent {
      NSEvent.mouseEvent(
        with: kind, location: p, modifierFlags: .option, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func key(_ code: UInt16, _ string: String, _ flags: NSEvent.ModifierFlags = []) {
      view.keyDown(
        with: NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
          windowNumber: window.windowNumber, context: nil, characters: string,
          charactersIgnoringModifiers: string, isARepeat: false, keyCode: code)!)
    }
    let box = CGRect(x: 243, y: 340, width: 314, height: 181)
    let end = CGPoint(x: box.maxX, y: box.maxY)
    let before = CaptureTimer().enabled
    for state in [!before, before] {
      view.mouseDown(with: mouse(.leftMouseDown, view.timerPosition))
      view.mouseUp(with: mouse(.leftMouseUp, view.timerPosition))
      checkUI(CaptureTimer().enabled == state && view.box.isEmpty && !view.reviewing)
    }
    view.mouseDown(with: mouse(.leftMouseDown, box.origin))
    view.mouseDragged(with: mouse(.leftMouseDragged, end))
    view.mouseUp(with: mouse(.leftMouseUp, end))
    checkUI(view.reviewing && view.box == box && action == nil)
    let bar = view.subviews.last!.frame
    let controls = (view.subviews.last as! NSHostingView<RecordingOptions>).rootView
    let timer = NSHostingView(rootView: controls.timerButton.buttonStyle(.plain))
    let label = (L("Off") as NSString).size(withAttributes: [
      .font: NSFont.systemFont(ofSize: 12, weight: .medium)
    ])
    checkUI(
      controls.timing.countdown == 0 && timer.fittingSize.width >= label.width + 20,
      "The timer fits its localized Off label and icon")
    checkUI(view.bounds.contains(bar) && bar.maxY < box.minY && abs(bar.midX - box.midX) < 1)
    checkUI(abs(box.minY - (bar.maxY - 8) - 40) <= 1 && bar.width > 360 && bar.height <= 205)
    let studio = UserDefaults.standard.bool(forKey: "studioMode")
    key(36, "\r")
    checkUI(action == (studio ? .studio : .video))
    key(36, "\r", .shift)
    checkUI(action == (studio ? .video : .studio))
    view.recordingInsertion = true
    view.review()
    key(36, "\r", .option)
    checkUI(action == .video && view.subviews.last!.frame.height < bar.height)
    view.recordingInsertion = false
    view.review()
    logQA("One recording panel, alternate video shortcut and insert-only keyboard routing OK")
    // Document the selected area using the same synthetic dashboard as the ruler.
    let desktop = view.bitmapImageRepForCachingDisplay(in: frame)!
    let context = NSGraphicsContext(bitmapImageRep: desktop)!.cgContext
    context.setFillColor(window.backgroundColor.cgColor)
    context.fill(frame)
    context.draw(dashboard(scale: 2, secondGap: 24), in: box)
    view.snapshot = desktop.cgImage
    view.freeze = true
    documentWindow(window, "recording")
    let prefs = UserDefaults.standard
    let oldMode = prefs.object(forKey: "studioMode")
    prefs.set(true, forKey: "studioMode")
    view.recordingTiming.countdown = 5
    view.cameraChoice.enabled = true
    view.review()
    let diameter = floor(min(box.width, box.height) * 0.12) * 2
    let portrait = CameraPortrait(
      frame: CameraPortrait.windowFrame(
        for:
          CGRect(x: box.maxX - diameter - 8, y: box.minY + 8, width: diameter, height: diameter)))
    portrait.image = cameraAvatar().cgImage(forProposedRect: nil, context: nil, hints: nil)
    view.addSubview(portrait)
    documentWindow(window, "recording-zooms")
    let rendered = NSBitmapImageRep(
      data: try! Data(contentsOf: dir.appendingPathComponent("recording-zooms.png")))!
    let scale = CGFloat(rendered.pixelsWide) / frame.width
    for x in [portrait.frame.minX + 3, portrait.frame.maxX - 3] {
      let pixel = rendered.colorAt(
        x: Int(x * scale), y: Int((frame.height - portrait.frame.minY - 3) * scale))
      checkUI(
        (pixel?.usingColorSpace(.deviceRGB)?.blueComponent ?? 0) > 0.65,
        "The camera must leave the selected desktop visible outside the circle")
    }
    // The synthetic avatar is indigo at the horizontal edges. A white rim
    // turns these pixels light even though the camera center is unchanged.
    let radius = diameter / 2
    for side: CGFloat in [-1, 1] {
      let x = portrait.frame.midX + side * (radius - 0.5 / scale)
      let edge = rendered.colorAt(
        x: Int(x * scale), y: Int((frame.height - portrait.frame.midY) * scale))
      checkUI(
        (edge?.usingColorSpace(.sRGB)?.redComponent ?? 1) < 0.55,
        "Camera pixels reach the edge without a white outline")
    }
    portrait.removeFromSuperview()
    view.cameraChoice.enabled = false
    view.recordingTiming.countdown = 0
    view.recordingInsertion = true
    view.review()
    documentWindow(window, "recording-insert")
    view.recordingInsertion = false
    prefs.set(oldMode, forKey: "studioMode")
    view.review()
    view.freeze = false
    view.snapshot = nil
    key(36, "\r", .option)
    checkUI(action == .gif)
    key(3, "f")
    checkUI(view.box == frame && view.reviewing)
    checkUI(!view.cameraChoice.enabled)
    key(8, "c")
    checkUI(view.cameraChoice.enabled)
    view.recordableWindows = [(45, box)]
    key(49, " ")
    let point = CGPoint(x: box.midX, y: box.midY)
    view.mouseDown(with: mouse(.leftMouseDown, point))
    view.mouseUp(with: mouse(.leftMouseUp, point))
    checkUI(view.selectedRecordingWindow == 45 && view.reviewing && view.box == box)
    checkUI(!view.cameraChoice.enabled)
    let panel = view.subviews.last as! NSHostingView<RecordingOptions>
    action = nil
    panel.rootView.apply(CGSize(width: box.width + 8, height: box.height), .video)
    checkUI(action == nil && view.reviewing && view.selectedRecordingWindow == nil)
    key(36, "\r")
    checkUI(action != nil)
    view.box = box
    view.selectedRecordingWindow = 45
    view.review()
    key(124, "")
    checkUI(!view.cameraChoice.enabled)
    logQA("Camera toggle resets on window selection and stays off after resize")
    checkUI(view.selectedRecordingWindow == nil && view.box.minX == box.minX + 1)
    view.resetSelection()
    view.recordAction = nil
    view.choosingWindow = true
    var selected: CGRect?
    view.finish = { selected = $0 }
    view.mouseDown(with: mouse(.leftMouseDown, point))
    checkUI(view.selectedRecordingWindow == 45 && selected == box && !view.reviewing)
    logQA(
      "Timer badge, timed window, recording area, window, full screen, GIF shortcut, resize and cancel OK")
  }
#endif
#if DEBUG
  import AVFoundation
  import MacAdapters
  import Capture
  import ScreenCaptureKit

  @MainActor private final class FixtureSource: RecordingSource {
    let fixture: URL
    weak var session: RecordingSession?
    init(_ fixture: URL, session: RecordingSession) {
      self.fixture = fixture
      self.session = session
    }
    func start(_ target: RecordingTarget, to url: URL) async throws {
      try FileManager.default.copyItem(at: fixture, to: url)
      session?.started()
    }
    func stop() async throws { session?.finished() }
  }

  private struct DisplayFixture: ScreenCapturing {
    let png: Data
    func capture(_ request: CaptureRequest) throws -> [Data] {
      guard request.target == .display(1), request.delay == 0, !request.sound else {
        return []
      }
      return [png]
    }
  }

  @MainActor private func verifyTimedFullscreen() async {
    let image = dashboard(scale: 2, secondGap: 24)
    let app = AppController(screenshots: DisplayFixture(png: image.pngData()!))
    let screen = NSScreen.screens[0]
    let prefs = UserDefaults.standard
    let keys = [CaptureTimer.enabledKey, CaptureTimer.secondsKey]
    let saved = keys.map { ($0, prefs.object(forKey: $0)) }
    defer { for (key, value) in saved { prefs.set(value, forKey: key) } }
    prefs.set(true, forKey: CaptureTimer.enabledKey)
    prefs.set(1, forKey: CaptureTimer.secondsKey)
    app.captureLive(.display(1))
    try? await Task.sleep(for: .milliseconds(350))
    checkUI(app.busy && app.previews.isEmpty, "Timer did not delay full-screen capture")
    await expectEventually("Timed full-screen capture arrived") { !app.busy }
    guard let card = app.previews.last else { checkUI(false, "Missing full-screen card"); return }
    if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      guard let flight = card.flight else { checkUI(false, "Missing full-screen animation"); return }
      checkUI(flight.transition.source == screen.frame && flight.transition.destination == card.frame)
      checkUI(flight.window.isVisible && flight.window.ignoresMouseEvents)
      try? await Task.sleep(for: .milliseconds(80))
      if let layer = flight.card.presentation() {
        logQA("Animated full-screen bounds: " + NSStringFromRect(layer.frame))
        checkUI(layer.bounds.width > card.frame.width && layer.bounds.width <= screen.frame.width)
      }
    }
    await expectEventually("Full-screen cutout settled") { card.flight == nil }
    app.closeOverlay(card)
  }

  @MainActor func verifyRecordingDelivery(_ controller: AppController, movie: URL) async {
    await verifyTimedFullscreen()
    let fm = FileManager.default
    let folder = dir.appendingPathComponent(UUID().uuidString)
    try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: folder) }
    let id = UUID().uuidString
    let defaults = UserDefaults(suiteName: id)!
    defer { defaults.removePersistentDomain(forName: id) }
    let display = CGMainDisplayID()
    let desktop = CGDisplayBounds(display)
    let rect = CGRect(
      x: min(350, desktop.width - 400), y: min(350, desktop.height - 230), width: 380, height: 205)
    defaults.set(false, forKey: "recordCursor")
    defaults.set(3, forKey: "recordCountdown")
    let countdown = RecordingTarget(
      rect, display: display, window: nil, mode: .video, defaults: defaults)
    let cancelled = RecordingSession(target: countdown, owner: controller)
    controller.recorder = cancelled
    let task = Task {
      try await cancelled.start(
        source: FixtureSource(movie, session: cancelled), folder: folder, ext: "mov")
    }
    try? await Task.sleep(for: .milliseconds(75))
    checkUI(cancelled.shade.panels[display]?.isVisible == true)
    checkUI(cancelled.countdown.remaining == 3 && cancelled.countdown.panel?.isVisible == true)
    await documentTimer(cancelled.countdown.panel!, "capture-countdown")
    controller.stopRecording()
    checkUI(cancelled.shade.panels.isEmpty && cancelled.countdown.panel == nil)
    task.cancel()
    _ = await task.result
    checkUI(cancelled.phase == .done && controller.recorder == nil)
    checkUI((try! fm.contentsOfDirectory(atPath: folder.path)).isEmpty)
    logQA("Countdown cancellation leaves no file")
    defaults.set(0, forKey: "recordCountdown")
    let failed = RecordingSession(
      target: RecordingTarget(
        rect, display: display, window: nil, mode: .studio, defaults: defaults),
      owner: controller
    ) { result in
      if case .success = result { checkUI(false, "Unexpected output after failure") }
    }
    controller.recorder = failed
    try! await failed.start(
      source: FixtureSource(movie, session: failed), folder: folder, ext: "mov")
    checkUI(failed.shade.panels[display]?.isVisible == true)
    failed.failed(RecordingFailure.timeout)
    checkUI(failed.shade.panels.isEmpty && controller.recorder == nil)
    logQA("Recorder failure clears the shade")
    await verifyCameraTake(
      controller, area: rect, display: display, folder: folder,
      movie: movie, defaults: defaults)
    for mode in [RecordingMode.video, .gif] {
      if mode == .gif && MovieExport() == nil {
        logQA("GIF skipped without FFmpeg")
        continue
      }
      let target = RecordingTarget(
        rect, display: display, window: nil, mode: mode, defaults: defaults)
      var result: Result<URL, Error>?
      let session = RecordingSession(target: target, owner: controller) { result = $0 }
      controller.recorder = session
      try! await session.start(
        source: FixtureSource(movie, session: session), folder: folder, ext: "mov")
      checkUI(session.phase == .recording)
      if mode == .video {
        try? await Task.sleep(for: .milliseconds(320))
        verifyLiveShade(session, display: display, rect: rect)
      }
      controller.stopRecording()
      checkUI(session.shade.panels.isEmpty)
      controller.stopRecording()
      await expectEventually("Recording completed once") { result != nil }
      checkUI(controller.recorder == nil && session.phase == .done)
      let url = try! result!.get()
      let frame = RecordingGeometry.appKitFrame(rect, mainTop: NSScreen.screens[0].frame.maxY)
      if let card = await controller.recordingPreview(url, from: frame, clicks: []) {
        checkUI(card.recordingURL == url && card.savedAutomatically)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
          checkUI(card.flight?.transition.source == frame, "Missing movie arrival")
        }
        await expectEventually("Recording arrived as a file card") { card.flight == nil }
        let center = CGPoint(x: card.frame.width / 2, y: card.frame.height / 2)
        checkUI(card.previewCursor(at: center) == .openHand, "Recording card cursor")
        if mode == .video { documentWindow(card, "recording-preview") }
        controller.closeOverlay(card)
        checkUI(fm.fileExists(atPath: url.path))
      } else {
        checkUI(false, "Missing recording card")
      }
      if mode == .gif {
        let data = try! Data(contentsOf: url)
        checkUI(data.starts(with: Data("GIF8".utf8)) && data.count > 1024)
        logQA("Recorded fixture converted to GIF")
      } else {
        checkUI(fm.contentsEqual(atPath: url.path, andPath: movie.path))
        logQA("Recorded fixture saved without a destination dialog")
      }
    }
    let segmented = RecordingTarget(rect, display: display, window: nil, mode: .video, defaults: defaults)
    var failure: Result<URL, Error>?
    let retry = RecordingSession(target: segmented, owner: controller) { failure = $0 }
    controller.recorder = retry
    let missing = folder.appendingPathComponent("missing.mov")
    try! await retry.start(source: FixtureSource(movie, session: retry), folder: folder, ext: "mov") {
      [unowned retry] in FixtureSource(missing, session: retry)
    }
    retry.restart()
    await expectEventually("Failed restart reports the previous take") { failure != nil }
    guard case .failure(let error)? = failure, let recovered = (error as? RecordingRecovery)?.urls.first
    else { checkUI(false, "Lost the previous take after restart failed"); return }
    checkUI(fm.contentsEqual(atPath: recovered.path, andPath: movie.path))
    checkUI(retry.shade.panels.isEmpty && controller.recorder == nil)

    var combined: Result<URL, Error>?
    var hasAccess = true
    var hasMic = true
    var reports = 0
    let access = ScreenCapturePermission(preflight: { hasAccess })
    access.mediaAllowed = { $0 == .microphone && hasMic }
    access.guide = { panes in
      checkUI(panes == (hasAccess ? [.screen, .microphone] : [.screen]))
      reports += 1
    }
    let owner = AppController(screenPermission: access, privacyRules: PrivacyRuleBook())
    defer { NSStatusBar.system.removeStatusItem(owner.item) }
    defaults.set(true, forKey: "mic")
    let narrated = RecordingTarget(rect, display: display, window: nil, mode: .video, defaults: defaults)
    defaults.set(false, forKey: "mic")
    let take = RecordingSession(target: narrated, owner: owner) { combined = $0 }
    owner.recorder = take
    try! await take.start(source: FixtureSource(movie, session: take), folder: folder, ext: "mov") {
      [unowned take] in FixtureSource(movie, session: take)
    }
    try? await Task.sleep(for: .milliseconds(150))
    if let bar = take.bar.panel, let opening = take.shade.currentFrame {
      checkUI(bar.isVisible && !bar.frame.intersects(opening) && !bar.isKeyWindow)
      await documentTimer(bar, "recording-bar")
    } else {
      checkUI(false, "Missing recording controls")
    }
    take.restart()
    await expectEventually("Restarted the recording") { take.phase == .recording }
    await expectEventually("The replacement has recorded at least one second") { take.bar.elapsed > 0 }
    let recordedSeconds = take.bar.elapsed
    hasAccess = false
    take.restart()
    await expectEventually("A blocked restart preserves the paused recording") {
      take.phase == .paused && reports == 1
    }
    checkUI(take.bar.ready && take.bar.paused && combined == nil)
    checkUI(take.bar.elapsed >= recordedSeconds, "A blocked restart keeps the paused timer")
    try? await Task.sleep(for: .milliseconds(150))
    await documentTimer(take.bar.panel!, "recording-paused")
    take.resume()
    take.restart()
    checkUI(
      take.phase == .paused && take.bar.ready && take.bar.paused && reports == 3,
      "Blocked Resume and Restart keep the previous take and open the hub")
    hasAccess = true
    hasMic = false
    take.resume()
    take.restart()
    checkUI(
      take.phase == .paused && take.bar.ready && reports == 5 && combined == nil,
      "A revoked microphone blocks both actions before changing the paused take")
    hasMic = true
    take.resume()
    await expectEventually("Resumed the recording") { take.phase == .recording }
    checkUI(take.bar.elapsed >= recordedSeconds, "A blocked restart preserves elapsed time on resume")
    take.pause()
    await expectEventually("Paused again") { take.phase == .paused }
    take.stop()
    await expectEventually("Saved the paused recording") { combined != nil }
    checkUI(take.bar.panel == nil && owner.recorder == nil)
    do {
      let result = try combined!.get()
      let actual = try await AVURLAsset(url: result).load(.duration).seconds
      let expected = try await AVURLAsset(url: movie).load(.duration).seconds * 2
      checkUI(
        abs(actual - expected) < 0.1, "Unexpected duration after restart and pause: \(actual) / \(expected)")
      logQA("Restart discarded the first take. Joined exactly two clips into \(actual) s.")
    } catch { checkUI(false, "Joining recorded clips failed: \(error)") }
    guard #available(macOS 15.0, *) else { return }
    let window = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 400, height: 240), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.backgroundColor = .systemBlue
    window.animationBehavior = .none
    window.center()
    window.orderFrontRegardless()
    window.display()
    defer { window.close() }
    let number = CGWindowID(window.windowNumber)
    guard let content = try? await SCShareableContent.currentProcess,
      content.windows.contains(where: { $0.windowID == number }),
      let screen = window.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
        as? NSNumber
    else {
      logQA("Native recording skipped because the test window is unavailable")
      return
    }
    func selectedFrame() -> CGRect {
      RecordingGeometry.appKitFrame(window.frame, mainTop: NSScreen.screens.first!.frame.maxY)
    }
    let target = RecordingTarget(
      selectedFrame(), display: screen.uint32Value, window: number, mode: .video, defaults: defaults
    )
    var result: Result<URL, Error>?
    let session = RecordingSession(target: target, owner: controller) { result = $0 }
    controller.recorder = session
    do {
      try await session.start(
        source: NativeRecordingSource(session: session), folder: folder, ext: "mp4")
      await expectEventually("Native recorder confirmed start") {
        session.phase == .recording || session.phase == .done
      }
      let panel = session.shade.panels[screen.uint32Value]
      let live = panel?.contentView as? RecordingShadeView
      func followsWindow() -> Bool {
        guard let panel, let live else { return false }
        return panel.convertToScreen(live.opening) == window.frame
      }
      if session.phase == .recording { checkUI(followsWindow(), "Initial window position") }
      for i in 0..<18 {
        if i == 9 {
          session.pause()
          await expectEventually("Paused native capture") { session.phase == .paused || result != nil }
          if result != nil { break }
          session.resume()
          await expectEventually("Resumed native capture") { session.phase == .recording || result != nil }
          if result != nil { break }
        }
        if i == 4 {
          window.setFrameOrigin(CGPoint(x: window.frame.minX + 30, y: window.frame.minY - 20))
        }
        if i == 12 { checkUI(followsWindow(), "Window moved without the shade") }
        window.backgroundColor = i < 10 ? .systemBlue : .systemGreen
        window.display()
        try await Task.sleep(for: .milliseconds(100))
        if result != nil { break }
      }
      session.stop()
      checkUI(panel?.isVisible != true && session.shade.panels.isEmpty)
      await expectEventually("Native recording session closed") { result != nil }
      let url = try result!.get()
      let asset = AVURLAsset(url: url)
      let duration = try await asset.load(.duration).seconds
      let tracks = try await asset.loadTracks(withMediaType: .video)
      let audio = try await asset.loadTracks(withMediaType: .audio)
      checkUI(duration > 0 && tracks.count == 1 && audio.isEmpty && url.pathExtension == "mp4")
      let expected = RecordingTarget.pixels(target.selection.size, scale: window.backingScaleFactor)
      let reader = try AVAssetReader(asset: asset)
      let output = AVAssetReaderTrackOutput(
        track: tracks[0],
        outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
      reader.add(output)
      checkUI(reader.startReading())
      var colors = [Int]()
      while let sample = output.copyNextSampleBuffer(),
        let frame = CMSampleBufferGetImageBuffer(sample)
      {
        let width = CVPixelBufferGetWidth(frame)
        let height = CVPixelBufferGetHeight(frame)
        checkUI(
          width == Int(expected.width) && height == Int(expected.height),
          "Expected \(expected), got \(width) × \(height)")
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
        let center = CVPixelBufferGetBaseAddress(frame)!.advanced(
          by: height / 2 * CVPixelBufferGetBytesPerRow(frame) + width / 2 * 4
        ).assumingMemoryBound(to: UInt8.self)
        colors.append(Int(center[0]) - Int(center[1]))
        let row = CVPixelBufferGetBytesPerRow(frame)
        let pixels = CVPixelBufferGetBaseAddress(frame)!.assumingMemoryBound(to: UInt8.self)
        for (x, y) in [
          (0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1), (0, height / 2),
          (width - 1, height / 2), (width / 2, 0), (width / 2, height - 1),
        ] {
          for channel in 0..<3 {
            checkUI(
              abs(Int(pixels[y * row + x * 4 + channel]) - Int(center[channel])) < 18,
              "Unexpected pixel at (\(x), \(y)) in frame \(colors.count)")
          }
        }
      }
      checkUI(reader.status == .completed && colors.count >= 2)
      logQA(
        "Recording geometry: \(target.selection.size) → \(expected), \(colors.count) frames, \(duration) s, blue-green range \(colors.min()!) to \(colors.max()!)"
      )
      checkUI(colors.max()! - colors.min()! > 75, "Recording did not preserve animated frames")
      logQA(
        "Native MP4 of moving test window decoded with both colors, clean corners and edges, no audio"
      )
    } catch {
      if session.phase != .done { session.failed(error) }
      if !CGPreflightScreenCaptureAccess() && (error as NSError).code == -3801 {
        logQA("Native recording skipped without screen permission")
      } else {
        checkUI(false, "Native recording failed: \(error)")
      }
    }
  }
#endif
#if DEBUG
  @MainActor private func verifyLiveShade(
    _ session: RecordingSession, display: CGDirectDisplayID, rect: CGRect
  ) {
    guard let panel = session.shade.panels[display],
      let view = panel.contentView as? RecordingShadeView
    else {
      checkUI(false, "Missing live recording shade")
      return
    }
    checkUI(panel.isVisible && panel.ignoresMouseEvents && !panel.isKeyWindow && !panel.hasShadow)
    checkUI(
      view.opening
        == CGRect(
          x: rect.minX, y: panel.frame.height - rect.maxY, width: rect.width, height: rect.height))
    if !view.stopButton.isEmpty {
      checkUI(view.stopButton.size == CGSize(width: 18, height: 18))
      logQA("Menu stop opening: \(view.stopButton)")
    } else {
      logQA("Menu stop opening unavailable")
    }
    panel.display()
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent("recording-live.png"))
    let scale = panel.backingScaleFactor
    let box = rect.applying(CGAffineTransform(scaleX: scale, y: scale))
    func alpha(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
      rep.colorAt(x: Int(x), y: Int(y))!.alphaComponent
    }
    for x in [box.minX, box.midX, box.maxX - 1] {
      checkUI(alpha(x, box.minY) == 0 && alpha(x, box.maxY - 1) == 0)
      checkUI(abs(alpha(x, box.minY - 1) - 0.5) < 0.01 && abs(alpha(x, box.maxY) - 0.5) < 0.01)
    }
    for y in [box.minY, box.midY, box.maxY - 1] {
      checkUI(alpha(box.minX, y) == 0 && alpha(box.maxX - 1, y) == 0)
      checkUI(abs(alpha(box.minX - 1, y) - 0.5) < 0.01 && abs(alpha(box.maxX, y) - 0.5) < 0.01)
    }
    logQA("Click-through recording shade: 50% outside, clear to all four edges at \(scale)×")
  }
#endif
#if DEBUG
  /// Diagonal bands make the glass visible on both light and dark content.
  /// Keep all backdrop pixels inside this test window.
  private final class TimerBackdrop: NSView {
    override func draw(_ dirtyRect: NSRect) {
      NSGradient(colors: [
        NSColor(srgbRed: 0.03, green: 0.09, blue: 0.28, alpha: 1),
        NSColor(srgbRed: 0.12, green: 0.39, blue: 0.82, alpha: 1),
        NSColor(srgbRed: 0.58, green: 0.86, blue: 0.99, alpha: 1),
        .white,
      ])?.draw(in: bounds, angle: 18)
      let path = NSBezierPath()
      for x in stride(from: -bounds.height, to: bounds.width, by: 62) {
        path.move(to: CGPoint(x: x, y: 0))
        path.line(to: CGPoint(x: x + bounds.height * 0.55, y: bounds.height))
      }
      NSColor.white.withAlphaComponent(0.55).setStroke()
      path.lineWidth = 15
      path.stroke()
    }
  }

  @MainActor private func verifyCameraTake(
    _ controller: AppController, area: CGRect,
    display: CGDirectDisplayID, folder: URL, movie: URL, defaults: UserDefaults
  ) async {
    // Only a synthetic source and synthetic decoded buffers enter this recording.
    let avatar = try! await makeStudioFixture(cameraAvatar())
    defer { try? FileManager.default.removeItem(at: avatar) }
    let camera = CameraBubble { feed in
      feed.images.continuation.yield(cameraAvatar().cgImage(forProposedRect: nil, context: nil, hints: nil)!)
    }
    try! await camera.preview { area }
    let preview = camera.panel
    let target = RecordingTarget(
      area, display: display, window: nil, mode: .studio,
      camera: true, defaults: defaults)
    var delivered: Result<URL, Error>?
    let session = RecordingSession(target: target, owner: controller, preview: camera) { delivered = $0 }
    controller.recorder = session
    try! await session.start(source: FixtureSource(movie, session: session), folder: folder, ext: "mov") {
      [unowned session] in FixtureSource(movie, session: session)
    }
    checkUI(
      preview != nil && preview === camera.panel && session.phase == .recording,
      "The preview is reused by the recorder")
    for index in 0...1 {
      let asset = AVURLAsset(url: avatar)
      let track = try! await asset.loadTracks(withMediaType: .video).first!
      let reader = try! AVAssetReader(asset: asset)
      let video = AVAssetReaderTrackOutput(
        track: track,
        outputSettings: [
          kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
      reader.add(video)
      checkUI(reader.startReading())
      let feed = camera.frames
      feed.queue.sync {
        while let sample = video.copyNextSampleBuffer() { feed.consume(sample) }
      }
      if index == 0 {
        session.pause()
        await expectEventually("Camera and screen pause together") { session.phase == .paused }
        checkUI(camera.panel == nil)
        session.resume()
        await expectEventually("Camera and screen resume together") { session.phase == .recording }
      }
    }
    session.stop()
    await expectEventually("Saved an editable two-source recording") { delivered != nil }
    guard case .success(let screen)? = delivered else {
      checkUI(false, "Failed to save the two-source recording")
      return
    }
    let directory = screen.deletingLastPathComponent()
    let project = directory.appendingPathComponent(directory.lastPathComponent + ".recortevideo")
    let reopened = try! MovieProjectStore.load(project)
    checkUI(reopened.source == screen && reopened.settings?.overlay?.url.lastPathComponent == "Camera.mov")
    checkUI(camera.panel == nil && controller.recorder == nil)
    logQA("Editing the camera uses a separate source after pause, resume, stop and reopen")
  }

  /// AppKit's bitmap cache omits the compositor material on macOS 26.
  @MainActor private func documentTimer(_ panel: NSPanel, _ name: String) async {
    guard let controls = panel.contentView else { checkUI(false, "Missing timer view"); return }
    let backdrop = TimerBackdrop(frame: controls.bounds)
    panel.contentView = backdrop
    backdrop.addSubview(controls)
    controls.frame = backdrop.bounds
    defer { controls.removeFromSuperview(); panel.contentView = controls }
    panel.displayIfNeeded()
    try? await Task.sleep(for: .milliseconds(100))
    if #available(macOS 15, *),
      let content = try? await SCShareableContent.currentProcess,
      let window = content.windows.first(where: { $0.windowID == CGWindowID(panel.windowNumber) })
    {
      let configuration = SCStreamConfiguration()
      configuration.width = Int(panel.frame.width * 2)
      configuration.height = Int(panel.frame.height * 2)
      configuration.showsCursor = false
      configuration.ignoreShadowsSingleWindow = true
      let filter = SCContentFilter(desktopIndependentWindow: window)
      if let pixels = try? await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: configuration),
        let png = pixels.pngData()
      {
        try! png.write(to: dir.appendingPathComponent(name + ".png"))
        logQA("Composited " + name)
        return
      }
    }
    documentWindow(panel, name)
  }
#endif
