#if DEBUG
  import AppKit
  import SwiftUI
  @testable import RecorteApp

  @MainActor func verifyCameraPreview() async {
    guard let screen = NSScreen.main else { checkUI(false, "No test screen"); return }
    let picker = AreaPicker()
    let window = RegionWindow(
      contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.animationBehavior = .none
    window.setFrame(screen.frame, display: false)
    let view = RegionView(frame: CGRect(origin: .zero, size: screen.frame.size))
    window.contentView = view
    window.backgroundColor = .systemIndigo
    picker.windows = [window]
    let original = CGRect(x: 70, y: 305, width: 500, height: 300)
    let id = UUID().uuidString
    let defaults = UserDefaults(suiteName: id)!
    defaults.set(true, forKey: "mic")
    var granted = Set<PermissionPane>([.screen])
    let guide = PermissionGuide(
      allowed: { granted.contains($0) },
      launch: { _ in
        checkUI(false, "Permission simulation opened Settings"); return false
      })
    var starts = 0
    let bubble = CameraBubble { feed in
      starts += 1
      feed.images.continuation.yield(cameraAvatar().cgImage(forProposedRect: nil, context: nil, hints: nil)!)
    }
    picker.recordingInputs = RecordingInputs(
      guide: guide, bubble: bubble, defaults: defaults,
      allowed: { granted.contains($0) })
    defer {
      picker.recordingInputs?.cancel()
      window.close()
      defaults.removePersistentDomain(forName: id)
    }
    picker.configureRecording(view)
    let otherDisplay = RegionView(frame: view.bounds)
    picker.configureRecording(otherDisplay)
    checkUI(view.recordingTiming === otherDisplay.recordingTiming, "Displays share the take's timer")
    var captures = 0
    view.finish = { _ in captures += 1 }
    view.box = original
    view.recordingTiming.countdown = 5
    view.review()
    let panel = view.subviews.last as! NSHostingView<RecordingOptions>
    window.orderFrontRegardless()
    panel.rootView.camera.wrappedValue = true
    checkUI(
      !window.isVisible && guide.summary?.isVisible == true && starts == 0,
      "The hub suspends the selector before opening the camera")
    checkUI(guide.report?.panes == [.screen, .camera, .microphone])
    guide.summary?.appearance = NSAppearance(named: .aqua)
    try? await Task.sleep(for: .milliseconds(200))
    documentWindow(guide.summary!, "permission-recording")
    granted.insert(.camera)
    guide.allow(.camera)
    checkUI(guide.report?.granted.contains(.camera) == true && !window.isVisible && captures == 0)
    granted.insert(.microphone)
    guide.allow(.microphone)
    await expectEventually("Granting both inputs restores the same selector and a live camera preview") {
      guide.summary == nil && window.isVisible && bubble.panel?.isVisible == true
        && (bubble.panel?.contentView as? CameraPortrait)?.image != nil
    }
    checkUI(view.box == original && view.reviewing && view.subviews.last === panel && captures == 0)
    checkUI(starts == 1 && bubble.panel?.ignoresMouseEvents == true && view.recordingTiming.countdown == 5)
    documentWindow(bubble.panel!, "camera-crop")
    func press(_ key: String, code: UInt16) {
      view.keyDown(
        with: NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [],
          timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
          charactersIgnoringModifiers: key, isARepeat: false, keyCode: code)!)
    }
    press("t", code: 17)
    checkUI(
      view.recordingTiming.countdown == 0 && otherDisplay.recordingTiming.countdown == 0
        && view.box == original, "T disables the visible delay")
    press("c", code: 8)
    checkUI(!view.cameraChoice.enabled && bubble.panel == nil, "C stops preview")
    press("c", code: 8)
    granted.remove(.microphone)
    view.inputChanged?()
    try? await Task.sleep(for: .milliseconds(150))
    checkUI(
      starts == 1 && bubble.panel == nil && guide.summary?.isVisible == true,
      "An immediate permission request cancels queued camera startup")
    granted.insert(.microphone)
    guide.allow(.microphone)
    await expectEventually("Camera can be switched back on without starting a take") {
      starts == 2 && (bubble.panel?.contentView as? CameraPortrait)?.image != nil
    }
    granted.remove(.microphone)
    view.recordAction?(.studio)
    checkUI(captures == 0 && !window.isVisible && guide.summary?.isVisible == true)
    guide.dismiss()
    checkUI(
      window.isVisible && view.box == original && captures == 0 && !defaults.bool(forKey: "mic"),
      "Closing the hub preserves the selection and disables the unavailable input")
    press("f", code: 3)
    checkUI(
      view.cameraChoice.enabled && view.box == view.bounds,
      "The fullscreen shortcut keeps camera enabled like the fullscreen button")
    view.recordAction?(.studio)
    checkUI(captures == 1 && picker.cameraEnabled && picker.recordingMode == .studio)
    logQA("Permission recovery, live preview, toggle, selection, and explicit recording action OK")
  }
#endif
