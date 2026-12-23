import AppKit

/// Keep the actual selector alive behind the media permission hub. No recording
/// command is replayed, even if the last grant arrives immediately.
@MainActor final class RecordingInputs {
  let bubble: CameraBubble
  let guide: PermissionGuide
  private let allowed: (PermissionPane) -> Bool
  private let defaults: UserDefaults
  private var pending = false
  private var preview: Task<Void, Never>?

  init(
    guide: PermissionGuide = .shared, bubble: CameraBubble = CameraBubble(),
    defaults: UserDefaults = .standard, allowed: @escaping (PermissionPane) -> Bool = { $0.allowed }
  ) {
    self.guide = guide
    self.bubble = bubble
    self.defaults = defaults
    self.allowed = allowed
  }

  func cancel() {
    preview?.cancel()
    preview = nil
    bubble.hide()
    if pending {
      pending = false
      guide.dismiss()
    }
  }

  func update(_ view: RegionView, picker: AreaPicker) {
    preview?.cancel()
    if !view.cameraChoice.enabled { bubble.hide() }
    guard review(view, picker: picker), view.cameraChoice.enabled else { return }
    preview = Task { [weak self, weak view, weak picker] in
      guard let self, let view, let picker, !Task.isCancelled, !self.pending,
        !picker.isFinished, view.cameraChoice.enabled
      else { return }
      do {
        try await bubble.preview { [weak view] in
          guard let view, let window = view.window, let top = NSScreen.screens.first?.frame.maxY else {
            return nil
          }
          let frame = window.convertToScreen(view.box.isEmpty ? view.bounds : view.box)
          return CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
        }
      } catch {
        guard !Task.isCancelled, !picker.isFinished, view.cameraChoice.enabled,
          !(error is CancellationError)
        else { return }
        view.setCamera(false)
        NSApp.presentError(error)
      }
    }
  }

  func review(_ view: RegionView, picker: AreaPicker) -> Bool {
    guard !pending, !picker.isFinished else { return false }
    let camera = view.cameraChoice.enabled && view.selectedRecordingWindow == nil
    let mic = defaults.bool(forKey: "mic")
    guard camera || mic else { return true }
    guard allowed(.screen) else { picker.screenAccessLost?(); return false }
    let panes = PermissionPane.recording(camera: camera, microphone: mic)
    guard panes.contains(where: { $0 != .screen && !allowed($0) }) else { return true }
    pending = true
    GuidedTour.shared.dismiss()
    preview?.cancel()
    bubble.hide()
    for window in picker.windows { window.orderOut(nil) }
    guide.show(panes) { [weak self, weak picker, weak view] granted in
      guard let self, self.pending, let picker, !picker.isFinished, let view else { return }
      self.pending = false
      guard self.allowed(.screen) else { picker.screenAccessLost?(); return }
      guard let window = view.window, picker.windows.contains(where: { $0 === window }),
        NSScreen.screens.contains(where: { $0.frame == window.frame })
      else { picker.windows.first?.dismiss?(); return }
      if camera { view.cameraChoice.enabled = granted.contains(.camera) && self.allowed(.camera) }
      if mic && (!granted.contains(.microphone) || !self.allowed(.microphone)) {
        self.defaults.set(false, forKey: "mic")
      }
      for item in picker.windows { item.orderFrontRegardless() }
      window.makeKey()
      window.makeFirstResponder(view)
      if view.cameraChoice.enabled { self.update(view, picker: picker) }
    }
    return false
  }
}
