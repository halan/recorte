import AVFoundation
import AppKit
import MacAdapters
import VideoStudio

extension AppController {
  @objc func stopRecording() { recorder?.stop() }

  func record(
    selection: CGRect, screen: NSScreen, window: CGWindowID?, mode: RecordingMode,
    camera: Bool = false, timing: RecordingTiming? = nil, preview: CameraBubble? = nil
  ) {
    guard !busy, recorder == nil, ensureScreenAccess() else { preview?.hide(); return }
    guard
      let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    else {
      preview?.hide()
      NSApp.presentError(RecordingFailure.target)
      return
    }
    if mode == .gif && MovieExport() == nil {
      info(L("Install FFmpeg to export video."))
      return
    }
    let target = RecordingTarget(
      selection, display: number.uint32Value, window: window, mode: mode,
      camera: camera, timing: timing)
    let session = RecordingSession(target: target, owner: self, preview: preview)
    recorder = session
    session.begin()
  }

  func deliverRecording(
    _ url: URL, mode: RecordingMode, clicks: [MovieClick], source: CGRect?,
    pointer: PointerTrack? = nil, project: URL? = nil
  ) {
    let d = UserDefaults.standard
    if d.bool(forKey: "copyRecording") {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.writeObjects([url as NSURL])
    }
    let edit =
      mode == .studio || (mode == .video && (d.object(forKey: "openStudio") as? Bool ?? true))
    let reveal = d.bool(forKey: "showRecording") || !edit
    Task {
      if d.bool(forKey: "preview"),
        let panel = await recordingPreview(
          url, from: source, clicks: clicks, pointer: pointer, project: project)
      {
        await panel.waitForArrival()
      }
      if reveal { NSWorkspace.shared.activateFileViewerSelecting([project ?? url]) }
      if edit {
        if let project { editVideo(project) } else { editVideo(url, clicks: clicks, pointer: pointer) }
      }
    }
  }
}

@MainActor final class RecordingSession: NSObject {
  private var lifecycle = RecordingLifecycle()
  var phase: RecordingLifecycle.Phase { lifecycle.phase }
  private weak var owner: AppController?
  private let target: RecordingTarget
  private let completion: ((Result<URL, Error>) -> Void)?
  private var source: RecordingSource?
  private let bubble: CameraBubble
  var previewWindowID: CGWindowID? { bubble.panel.map { CGWindowID($0.windowNumber) } }
  func hideCameraWindow() { bubble.panel?.orderOut(nil) }
  private var cameraTake = RecordingTake()
  private var cameraOutput: URL?
  let shade = RecordingShade()
  let bar = RecordingBar()
  let countdown = CaptureCountdown()
  private var lastFrame: CGRect?
  private var take = RecordingTake()
  private var elapsed: TimeInterval = 0
  private var began: TimeInterval = 0
  private var nextSource: (() -> RecordingSource)?
  func owns(_ candidate: RecordingSource) -> Bool { source === candidate }

  private func updateOverlays() {
    shade.update(target, button: status?.button)
    if let frame = shade.currentFrame {
      lastFrame = frame
      bar.position(frame)
    } else {
      bar.panel?.orderOut(nil)
    }
  }
  private var status: NSStatusItem?
  private var work: Task<Void, Never>?
  private var timer: Timer?
  private var watchdog: Task<Void, Never>?
  private let monitor = StudioClickMonitor()
  private var output: URL?
  private var export: MovieExport?
  init(
    target: RecordingTarget, owner: AppController, preview: CameraBubble? = nil,
    completion: ((Result<URL, Error>) -> Void)? = nil
  ) {
    self.bubble = preview ?? CameraBubble()
    self.completion = completion
    self.owner = owner
    self.target = target
  }
  private func installStatusItem() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    status = item
    item.button?.target = owner
    item.button?.action = #selector(AppController.stopRecording)
    item.button?.title = L("Cancel")
  }

  func begin() {
    guard let owner, owner.ensureScreenAccess() else { stop(); return }
    guard
      owner.screenPermission.reviewRecordingInputs(
        camera: target.camera,
        microphone: target.microphone)
    else { return }
    do {
      if target.camera, try !owner.screenPermission.ensureCamera() {
        stop()
        return
      }
      if target.microphone, try !owner.screenPermission.ensureMicrophone() {
        stop()
        return
      }
    } catch {
      failed(error)
      return
    }
    installStatusItem()
    work = Task { [weak self] in
      guard let self else { return }
      do {
        try Task.checkCancellation()
        let folder = try Self.destination()
        if #available(macOS 15.0, *) {
          try await self.start(
            source: NativeRecordingSource(session: self), folder: folder, ext: "mp4")
        } else {
          try await self.start(
            source: LegacyRecordingSource(session: self), folder: folder, ext: "mov")
        }
      } catch { if phase != .done { failed(error) } }
    }
  }

  private func canStartPart() -> Bool {
    guard let owner, owner.ensureScreenAccess() else { return false }
    return owner.screenPermission.reviewRecordingInputs(camera: target.camera, microphone: target.microphone)
  }

  func start(
    source: RecordingSource, folder: URL, ext: String,
    nextSource: (() -> RecordingSource)? = nil
  ) async throws {
    guard phase == .preparing else { return }
    if status == nil { installStatusItem() }
    self.nextSource = nextSource
    self.source = source
    let url = folder.appendingPathComponent(".Recorte-" + UUID().uuidString + "." + ext)
    output = url
    for remaining in (0..<target.countdown).reversed() {
      status?.button?.title = "\(remaining+1) · " + L("Cancel")
      shade.update(target, button: status?.button)
      countdown.show(remaining + 1, over: shade.currentFrame)
      try await Task.sleep(for: .seconds(1))
    }
    if target.countdown > 0 {
      countdown.hide()
      try await Task.sleep(for: .milliseconds(80))
    }
    try Task.checkCancellation()
    guard phase == .preparing else { return }
    guard canStartPart() else { stop(); return }
    guard lifecycle.start() else { return }
    prepareBar()
    armWatchdog()
    try await startPart(source, url)
  }

  private func startPart(_ source: RecordingSource, _ url: URL) async throws {
    if target.camera { try await bubble.show(in: target.selection) }
    if target.separateCamera {
      // The legacy screen recorder cannot exclude individual windows.
      if #available(macOS 15, *) {} else { bubble.panel?.orderOut(nil) }
    }
    try Task.checkCancellation()
    try await source.start(target, to: url)
  }

  private func prepareBar() {
    bar.session = self
    bar.ready = false
    if #available(macOS 15, *) { bar.allowInside = true }
    updateOverlays()
  }

  static func destination(defaults: UserDefaults = .standard) throws -> URL {
    let dir: URL
    if let folder = defaults.string(forKey: "recordFolder"), !folder.isEmpty {
      dir = URL(fileURLWithPath: folder, isDirectory: true)
    } else {
      let movies = try FileManager.default.url(
        for: .moviesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      dir = movies.appendingPathComponent("Recorte", isDirectory: true)
    }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }
  private func armWatchdog() {
    watchdog?.cancel()
    watchdog = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(20)) } catch { return }
      self?.failed(RecordingFailure.timeout)
    }
  }
  func started() {
    guard lifecycle.started() else { return }
    watchdog?.cancel()
    take.started()
    if target.separateCamera, let output {
      cameraTake.started()
      let file = output.deletingLastPathComponent().appendingPathComponent(".Camera-\(UUID().uuidString).mov")
      cameraOutput = file
      bubble.frames.startMovie(file)
    }
    if lifecycle.stopRequested {
      stop()
      return
    }
    if UserDefaults.standard.bool(forKey: "rememberRecordingArea") {
      UserDefaults.standard.set(NSStringFromRect(target.selection), forKey: "lastRecordingArea")
    }
    began = ProcessInfo.processInfo.systemUptime
    bar.elapsed = Int(elapsed)
    bar.paused = false
    bar.ready = true
    if target.mode == .studio, let top = NSScreen.screens.first?.frame.maxY {
      monitor.start(target.selection, top: top, offset: elapsed, bar: bar, track: target.editablePointer)
    }
    if let button = status?.button {
      button.image = NSImage(
        systemSymbolName: "stop.circle.fill", accessibilityDescription: L("Stop"))?
        .withSymbolConfiguration(.init(paletteColors: [.white, .systemRed]))
      button.imagePosition = .imageLeft
      button.title = String(format: " %02d:%02d", Int(elapsed) / 60, Int(elapsed) % 60)
      button.toolTip = L("Stop")
    }
    updateOverlays()
    // Follow a dragged window smoothly without polling Window Server at frame rate when idle.
    var lastRefresh = began
    var lastSecond = Int(elapsed)
    self.timer?.invalidate()
    let timer = Timer(timeInterval: target.window == nil ? 0.25 : 1.0 / 30, repeats: true) {
      [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if self.phase == .paused {
          if now - lastRefresh >= 0.24 {
            lastRefresh = now
            self.updateOverlays()
          }
          return
        }
        guard self.phase == .recording else { return }
        let elapsed = Int(self.elapsed + now - self.began)
        if elapsed != lastSecond {
          lastSecond = elapsed
          self.bar.elapsed = elapsed
          self.status?.button?.title = String(format: " %02d:%02d", elapsed / 60, elapsed % 60)
        } else if self.target.window != nil && now - lastRefresh < 0.24
          && NSEvent.pressedMouseButtons & 1 == 0
        {
          return
        }
        lastRefresh = now
        self.updateOverlays()
        if self.target.duration > 0 && elapsed >= self.target.duration { self.stop() }
      }
    }
    self.timer = timer
    RunLoop.main.add(timer, forMode: .common)
  }
  func pause() { interrupt(restart: false) }

  func restart() {
    if phase == .paused { resume(replacing: true) } else { interrupt(restart: true) }
  }

  private func interrupt(restart: Bool) {
    guard lifecycle.interrupt(restart: restart) else { return }
    // The current take remains usable if access is lost before its replacement starts.
    elapsed += ProcessInfo.processInfo.systemUptime - began
    endPart()
  }

  func resume(replacing: Bool = false) {
    guard phase == .paused, let previous = take.parts.last else { return }
    guard canStartPart() else {
      showPausedStatus()
      return
    }
    guard lifecycle.start() else { return }
    if replacing {
      elapsed = 0
      monitor.reset()
      bar.elapsed = 0
      take.requestRestart()
      if target.separateCamera { cameraTake.requestRestart() }
    }
    prepareBar()
    status?.button?.title = " …"
    let url = previous.deletingLastPathComponent()
      .appendingPathComponent(".Recorte-" + UUID().uuidString)
      .appendingPathExtension(previous.pathExtension)
    output = url
    let fresh: RecordingSource
    if let nextSource {
      fresh = nextSource()
    } else if #available(macOS 15, *) {
      fresh = NativeRecordingSource(session: self)
    } else {
      fresh = LegacyRecordingSource(session: self)
    }
    source = fresh
    armWatchdog()
    work = Task {
      do { try await startPart(fresh, url) } catch { if owns(fresh) { failed(error) } }
    }
  }

  private func showPausedStatus() {
    bar.paused = true
    bar.ready = true
    bar.elapsed = Int(elapsed)
    status?.button?.title = String(format: " Ⅱ %02d:%02d", Int(elapsed) / 60, Int(elapsed) % 60)
  }

  private func endPart() {
    guard let current = source else { return }
    monitor.stop()
    bar.ready = false
    bar.confirming = false
    if phase == .stopping {
      shade.hide()
      bar.close()
      timer?.invalidate()
      showSavingStatus()
    }
    armWatchdog()
    Task {
      do { try await current.stop() } catch { if owns(current) { failed(error) } }
    }
  }

  func stop() {
    switch lifecycle.stop() {
    case .cancel:
      cleanup()
      completion?(.failure(CancellationError()))
    case .wait:
      shade.hide()
      bar.close()
    case .stopSource: endPart()
    case .finish: finishMovie()
    case .ignore: break
    }
  }

  private func showSavingStatus() {
    status?.button?.image = nil
    status?.button?.toolTip = nil
    status?.button?.title = L("Saving…")
  }

  func failed(_ error: Error) {
    guard phase != .done && phase != .finishing else { return }
    let current = source
    Task { try? await current?.stop() }
    let frames = cameraOutput == nil ? nil : bubble.frames
    cleanup()
    if let frames {
      Task {
        try? await frames.finishMovie()
        recoverParts(error, additional: output)
      }
    } else {
      recoverParts(error, additional: output)
    }
  }

  private func recoverParts(_ error: Error, additional: URL? = nil) {
    let files = take.parts + cameraTake.parts + [additional, cameraOutput].compactMap { $0 }
    let recovery = RecordingRecovery(error, files: files, name: baseName())
    if let completion {
      completion(.failure(recovery.urls.isEmpty ? error : recovery))
    } else if recovery.urls.isEmpty {
      NSApp.activate(ignoringOtherApps: true)
      NSApp.presentError(error)
    } else {
      info(error.localizedDescription, recovery.paths)
      NSWorkspace.shared.activateFileViewerSelecting(recovery.urls)
    }
  }

  func finished() {
    guard let output else { return }
    if take.replacing && phase == .starting {
      failed(RecordingFailure.empty)
      return
    }
    watchdog?.cancel()
    source = nil
    take.append(output)
    self.output = nil
    if target.separateCamera {
      guard let file = cameraOutput else { failed(RecordingFailure.empty); return }
      let frames = bubble.frames
      cameraOutput = nil
      cameraTake.append(file)
      bubble.hide()
      work = Task {
        do { try await frames.finishMovie(); partReady() } catch { failed(error) }
      }
    } else {
      if target.camera { bubble.hide() }
      partReady()
    }
  }

  private func partReady() {
    let action = lifecycle.finishedPart()
    guard action != .ignore else { return }
    if action == .restart { resume(replacing: true); return }
    if action == .pause { showPausedStatus(); return }
    finishMovie()
  }

  private func finishMovie() {
    bar.close()
    shade.hide()
    watchdog?.cancel()
    monitor.stop()
    timer?.invalidate()
    showSavingStatus()
    work = Task {
      if target.separateCamera {
        do {
          let files = try await CameraProject.publish(
            screens: take.parts, cameras: cameraTake.parts,
            name: baseName(), corner: bubble.corner, clicks: monitor.clicks, pointer: monitor.pointer)
          cleanup()
          if let completion {
            completion(.success(files.screen))
          } else {
            owner?.deliverRecording(
              files.screen, mode: .studio, clicks: [], source: lastFrame,
              project: files.project)
          }
        } catch { cleanup(); recoverParts(error) }
        return
      }
      let output: URL
      do { output = try await RecordingParts.join(take.parts) } catch {
        cleanup()
        recoverParts(error)
        return
      }
      do {
        let asset = AVURLAsset(url: output)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
          throw RecordingFailure.empty
        }
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw RecordingFailure.empty }
        take.joined()
        if target.mode == .gif {
          guard let job = MovieExport() else { throw RecordingFailure.empty }
          let pixels = try await track.load(.naturalSize)
          let rate = try await track.load(.nominalFrameRate)
          let destination = output.deletingPathExtension().appendingPathExtension("gif")
          let fps = UserDefaults.standard.object(forKey: "studioGIF") as? Int ?? 15
          export = job
          try job.start(
            source: output, destination: destination,
            settings: RenderSettings(end: duration, gif: true, fps: fps), pixels: pixels,
            rate: Double(rate)
          ) { [weak self] result in
            guard let self else { return }
            do {
              try self.publish(result.get())
              try? FileManager.default.removeItem(at: output)
            } catch { self.recover(output, error) }
          }
        } else {
          try publish(output)
        }
      } catch {
        if take.parts.count > 1 {
          cleanup()
          recoverParts(error)
        } else {
          recover(output, error)
        }
      }
    }
  }

  private func publish(_ file: URL) throws {
    let url = try RecordingFiles.saveUnique(file, name: baseName())
    cleanup()
    if let completion {
      completion(.success(url))
      return
    }
    owner?.deliverRecording(
      url, mode: target.mode, clicks: monitor.clicks, source: lastFrame, pointer: monitor.pointer)
  }
  private func recover(_ file: URL, _ error: Error) {
    cleanup()
    if completion != nil {
      recoverParts(error, additional: file)
      return
    }
    if let bytes = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > 0 {
      let saved = (try? RecordingFiles.saveUnique(file, name: baseName())) ?? file
      info(error.localizedDescription, saved.path)
      NSWorkspace.shared.activateFileViewerSelecting([saved])
    } else {
      try? FileManager.default.removeItem(at: file)
      info(
        L("No playable video was recorded. Check screen recording access and try again."),
        error.localizedDescription)
    }
  }
  private func cleanup() {
    if target.camera { bubble.hide() }
    lifecycle.complete()
    countdown.hide()
    bar.close()
    shade.hide()
    work?.cancel()
    watchdog?.cancel()
    timer?.invalidate()
    monitor.stop()
    if let status { NSStatusBar.system.removeStatusItem(status) }
    status = nil
    source = nil
    export = nil
    if owner?.recorder === self { owner?.recorder = nil }
  }
}
// Pointer positions are opt-in and confined to the selected Studio region.
@MainActor private final class StudioClickMonitor {
  private var timer: Timer?
  private(set) var clicks: [MovieClick] = []

  private(set) var pointer: PointerTrack?
  func reset() { clicks.removeAll(); pointer = nil }
  func start(_ bounds: CGRect, top: CGFloat, offset: TimeInterval, bar: RecordingBar, track: Bool) {
    if track && pointer == nil { pointer = PointerTrack() }
    let began = ProcessInfo.processInfo.systemUptime
    var down = NSEvent.pressedMouseButtons & 1 != 0
    timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) {
      [weak self, weak bar] timer in
      guard let self else { timer.invalidate(); return }
      MainActor.assumeIsolated {
        guard track || self.clicks.count < 48 else { self.stop(); return }
        let pressed = NSEvent.pressedMouseButtons & 1 != 0
        defer { down = pressed }

        let p = NSEvent.mouseLocation

        let time = offset + ProcessInfo.processInfo.systemUptime - began
        let outsideBar = bar?.panel?.frame.contains(p) != true
        let location = CGPoint(x: p.x, y: top - p.y)
        if track, time - (self.pointer?.samples.last?.time ?? -1) >= 0.03 {
          let point =
            outsideBar && bounds.contains(location)
            ? CGPoint(
              x: (location.x - bounds.minX) / bounds.width, y: (location.y - bounds.minY) / bounds.height)
            : nil
          self.pointer?.samples.append(.init(time, point))
        }
        guard pressed && !down, outsideBar, self.clicks.count < 48,
          time - (self.clicks.last?.time ?? -3) > 2.15,
          let click = MovieClick(time: time, point: CGPoint(x: p.x, y: top - p.y), bounds: bounds)
        else { return }
        self.clicks.append(click)
      }
    }
  }
  func stop() {
    timer?.invalidate()
    timer = nil
  }
}
