import AVFoundation
import AppKit
import VideoStudio

enum CameraFailure: LocalizedError {
  case unavailable
  var errorDescription: String? { L("Check camera access and availability.") }
}

/// Session configuration and startRunning can block. Serialize them with shutdown.
final class CameraInput: @unchecked Sendable {
  let session = AVCaptureSession()
  let movie = AVCaptureMovieFileOutput()
  private let queue = DispatchQueue(label: "Recorte.camera")

  func start(recordable: Bool, frames: CameraFrames? = nil) async throws {
    guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
      throw CameraFailure.unavailable
    }
    try Task.checkCancellation()
    try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
      queue.async { [self] in
        do {
          if session.inputs.isEmpty {
            guard
              let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(for: .video)
            else { throw CameraFailure.unavailable }
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { throw CameraFailure.unavailable }
            session.addInput(input)
            if let frames {
              let data = AVCaptureVideoDataOutput()
              data.alwaysDiscardsLateVideoFrames = true
              data.setSampleBufferDelegate(frames, queue: frames.queue)
              guard session.canAddOutput(data) else { throw CameraFailure.unavailable }
              session.addOutput(data)
            } else if recordable {
              guard session.canAddOutput(movie) else { throw CameraFailure.unavailable }
              session.addOutput(movie)
            }
          }
          session.startRunning()
          guard session.isRunning else { throw CameraFailure.unavailable }
          done.resume()
        } catch { done.resume(throwing: error) }
      }
    }
    if Task.isCancelled { stop(); throw CancellationError() }
  }

  func stop() {
    queue.async { [self] in
      if movie.isRecording { movie.stopRecording() }
      session.stopRunning()
    }
  }
}

private func focusedField() -> CGRect? {
  guard AXIsProcessTrusted() else { return nil }
  let system = AXUIElementCreateSystemWide()
  AXUIElementSetMessagingTimeout(system, 0.05)
  func read(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(element, key as CFString, &value)
    return value
  }
  guard let raw = read(system, kAXFocusedUIElementAttribute),
    CFGetTypeID(raw) == AXUIElementGetTypeID()
  else { return nil }
  let field = raw as! AXUIElement
  AXUIElementSetMessagingTimeout(field, 0.05)
  guard let role = read(field, kAXRoleAttribute) as? String,
    [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
    let p = read(field, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
    let s = read(field, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID()
  else { return nil }
  var point = CGPoint.zero
  var size = CGSize.zero
  guard AXValueGetValue(p as! AXValue, .cgPoint, &point),
    AXValueGetValue(s as! AXValue, .cgSize, &size)
  else { return nil }
  return CGRect(origin: point, size: size)
}

@MainActor final class CameraBubble {
  private var input = CameraInput()
  private(set) var frames = CameraFrames()
  private(set) var panel: NSPanel?
  private var feed: Task<Void, Never>?
  private var startup: Task<Void, Error>?
  private var selectedArea: (() -> CGRect?)?
  private let startFeed: ((CameraFrames) async throws -> Void)?
  private var tracking: Task<Void, Never>?
  private(set) var corner = VideoOverlay.Corner.bottomRight

  init(startFeed: ((CameraFrames) async throws -> Void)? = nil) { self.startFeed = startFeed }

  func preview(_ area: @escaping () -> CGRect?) async throws {
    selectedArea = area
    try await prepare()
  }

  func show(in area: CGRect) async throws {
    selectedArea = { area }
    try await prepare()
    panel?.level = .floating
    place(area, focus: nil)
  }

  private func prepare() async throws {
    if let startup { try await startup.value; return }
    let task = Task { [weak self] in
      guard let self else { throw CancellationError() }
      if let startFeed {
        try await startFeed(frames)
      } else {
        try await input.start(recordable: false, frames: frames)
      }
      try Task.checkCancellation()
      display()
    }
    startup = task
    try await task.value
  }

  private func display() {
    let window = NSPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    window.animationBehavior = .none
    window.isReleasedWhenClosed = false
    window.isOpaque = false
    window.backgroundColor = .clear
    window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
    window.ignoresMouseEvents = true
    window.hidesOnDeactivate = false
    window.hasShadow = false
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    let view = CameraPortrait()
    window.contentView = view
    panel = window
    if let area = selectedArea?() { place(area, focus: nil) }
    window.orderFrontRegardless()
    feed = Task { [weak view, frames] in
      for await image in frames.images.stream {
        guard !Task.isCancelled else { break }
        view?.image = image
      }
    }
    tracking = Task { [weak self] in
      var field: CGRect?
      var tick = 0
      while !Task.isCancelled {
        if tick % 4 == 0 {
          field = await Task.detached(priority: .utility) { focusedField() }.value
        }
        guard !Task.isCancelled else { return }
        if let area = self?.selectedArea?() { self?.place(area, focus: field) }
        tick += 1
        try? await Task.sleep(for: .milliseconds(100))
      }
    }
  }

  private func place(_ area: CGRect, focus: CGRect?) {
    guard let top = NSScreen.screens.first?.frame.maxY, let panel else { return }
    let mouse = NSEvent.mouseLocation
    let pointer = CGPoint(x: mouse.x - area.minX, y: top - mouse.y - area.minY)
    let field = focus?.offsetBy(dx: -area.minX, dy: -area.minY)
    corner = corner.avoiding(pointer, focus: field, in: area.size)
    let box = corner.box(in: area.size).offsetBy(dx: area.minX, dy: area.minY)
    let frame = CameraPortrait.windowFrame(for: RecordingGeometry.appKitFrame(box, mainTop: top))
    if panel.frame != frame { panel.setFrame(frame, display: true) }
  }

  func hide() {
    guard startup != nil else { return }
    selectedArea = nil
    startup?.cancel()
    startup = nil
    feed?.cancel()
    feed = nil
    tracking?.cancel()
    panel?.close()
    panel = nil
    input.stop()
    input = CameraInput()
    frames = CameraFrames()
  }
}
