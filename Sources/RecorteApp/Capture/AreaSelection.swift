import AppKit
import Capture

extension AppController {
  func makeAreaPicker(includingPreviews: Bool = false) -> AreaPicker {
    GuidedTour.shared.dismiss()
    finishPreviewTransitions()
    let picker = AreaPicker()
    picker.screenAccessLost = { [weak self] in self?.screenAccessLost() }
    picker.rememberSelection = { [weak self] in self?.lastSelection = $0 }
    picker.switchCommand = { [weak self] in self?.perform($0) }
    picker.excludedWindowIDs = { [weak self] in
      guard !includingPreviews else { return [] }
      return self?.previews.filter { !$0.pinned && $0.isVisible }
        .map { CGWindowID($0.windowNumber) } ?? []
    }
    return picker
  }

  func beginSelection(_ start: @escaping @MainActor (AppController) -> Void) {
    guard !busy, !presentPendingReview() else { return }
    guard screenPermission.checksAsynchronously else {
      if ensureScreenAccess() { start(self) }
      return
    }
    captureWork.checkAccess(probe: screenPermission.revalidate) { [weak self] granted in
      guard let self else { return }
      if let menu = self.item.menu { self.updateAccessHint(in: menu) }
      guard granted, !self.presentPendingReview(), self.picker == nil, self.scroll == nil else { return }
      PermissionGuide.shared.dismiss()
      start(self)
    }
  }

  func startRuler() {
    beginSelection { $0.scheduleRuler() }
  }

  private func scheduleRuler() {
    let delay = CaptureTimer().delay
    guard delay > 0 else { openRuler(); return }
    captureWork.start(.ruler) { [self] in
      if await CaptureCountdown.wait(delay, over: nil), !Task.isCancelled, await screenPermission.revalidate()
      {
        openRuler()
      }
    }
  }

  private func openRuler() {
    let ruler = makeAreaPicker()
    picker = ruler
    ruler.ruler = true
    ruler.deliverObjects = { [weak self] crops, screen in
      for (index, crop) in crops.enumerated() {
        let source = crop.rect.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY)
        self?.receive(crop.png, scale: crop.scale, sourceRect: source, firstImage: index == 0)
      }
    }
    ruler.start(scrolling: false) { [weak self, weak ruler] box, screen in
      defer { self?.picker = nil }
      guard let box else { return }
      guard let image = ruler?.frozenCrop else {
        NSSound.beep()
        return
      }
      let origin = PreviewTransition.screenRect(box, primaryTop: NSScreen.screens.first?.frame.maxY ?? 0)
      self?.shutter.play(in: origin)
      let scale = screen?.backingScaleFactor ?? 1
      let shot = NSImage(cgImage: image, size: image.pointSize(at: scale))
      if let data = image.pngData(scale: scale) {
        self?.library.add(data, scale: scale, image: shot, region: origin)
      }
      if UserDefaults.standard.bool(forKey: "preview") {
        self?.makePreview(shot, scale: scale, sourceRect: origin)
      }
      self?.show(shot)
    }
  }

  func showRecordingOptions(selection: CGRect? = nil) {
    guard recorder == nil, picker == nil else { return }
    beginSelection { $0.openRecordingOptions(selection: selection) }
  }

  private func openRecordingOptions(selection: CGRect?) {
    guard recorder == nil, picker == nil else { return }
    let area = makeAreaPicker()
    area.recording = true
    area.chosenMode = .record
    let defaults = UserDefaults.standard
    area.previous = selection
    if selection == nil, defaults.bool(forKey: "rememberRecordingArea"),
      let value = defaults.string(forKey: "lastRecordingArea"),
      let top = NSScreen.screens.first?.frame.maxY
    {
      area.previous = RecordingOptions.validArea(
        value,
        screens: NSScreen.screens.map {
          CGRect(
            x: $0.frame.minX, y: top - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height
          )
        })
    }
    picker = area
    area.start(scrolling: false) { [weak self, weak area] box, screen in
      guard let self, let area, self.picker === area else { return }
      self.picker = nil
      guard let box, let screen, let mode = area.recordingMode else { return }
      self.record(
        selection: box, screen: screen, window: area.recordingWindow, mode: mode,
        camera: area.cameraEnabled, timing: area.timing, preview: area.recordingInputs?.bubble)
    }
  }

  func startScrolling(selection: CGRect? = nil, display: NSScreen? = nil) {
    beginSelection { $0.openScrolling(selection: selection, display: display) }
  }

  private func openScrolling(selection: CGRect?, display: NSScreen?) {
    let session = ScrollSession()
    session.presentReview = { [weak self] window in self?.presentWindow(window) }
    session.onCapture = { [weak self, weak session] in
      let source = session.map {
        PreviewTransition.screenRect($0.rect, primaryTop: NSScreen.screens.first?.frame.maxY ?? 0)
      }
      self?.receive($0, scale: session?.scale ?? 1, sourceRect: source, scroll: session?.metadata)
    }
    session.onClose = { [weak self, weak session] in
      if self?.scroll === session { self?.scroll = nil }
    }
    session.ensureScreenAccess = { [weak self] in self?.ensureScreenAccess() == true }
    session.screenStillAllowed = { CGPreflightScreenCaptureAccess() }
    session.confirmAccess = { [weak self] in self?.screenPermission.allowsDelivery() == true }
    session.showScrollingGuide = { [weak self] in self?.guidePermission([.screen, .accessibility]) }
    session.onMissingAccessibility = { [weak self] in self?.addAccessibilityHint() }
    session.makePicker = { [weak self] in self?.makeAreaPicker() ?? AreaPicker() }
    scroll = session
    session.start(selection: selection, display: display)
  }

  func chooseArea(_ command: AppCommand, action: CaptureAction = .standard) {
    beginSelection { $0.openArea(command, action: action) }
  }

  private func openArea(_ command: AppCommand, action: CaptureAction) {
    let settings = UserDefaults.standard
    lastMode = command
    let selection = makeAreaPicker(includingPreviews: true)
    picker = selection
    selection.allInOne = command == .allInOne
    selection.smartEnabled = command == .area || selection.allInOne
    selection.freeze = CaptureRequest.canUseSnapshot(
      allInOne: selection.allInOne || (command == .area && settings.bool(forKey: "freezeArea")),
      delay: CaptureTimer(settings).delay, showPointer: settings.bool(forKey: "pointer"),
      hideDesktop: settings.bool(forKey: "hideIconsOnCapture"))
    selection.previous = lastSelection ?? lastRect
    selection.start(scrolling: false) { [weak self, weak selection] box, screen in
      guard let self, let selection, self.picker === selection else { return }
      self.picker = nil
      guard let box else { return }
      let requested = selection.smartEnabled ? selection.chosenMode : command
      self.completeSelection(
        box, on: screen, command: requested, crop: selection.frozenCrop, action: action)
    }
  }

  private func completeSelection(
    _ box: CGRect, on screen: NSScreen?, command: AppCommand, crop: CGImage?, action: CaptureAction
  ) {
    switch command {
    case .scrolling: startScrolling(selection: box, display: screen)
    case .record: showRecordingOptions(selection: box)
    default:
      let ocr = command == .text
      if !ocr { lastRect = box }
      if !CaptureTimer().enabled, let data = crop?.pngData(scale: screen?.backingScaleFactor ?? 1) {
        let source = PreviewTransition.screenRect(
          box, primaryTop: NSScreen.screens.first?.frame.maxY ?? 0)
        receive(
          data, ocr: ocr, action: action, scale: screen?.backingScaleFactor ?? 1, sourceRect: source
        )
      } else {
        captureLive(.region(box), ocr: ocr, action: action)
      }
    }
  }
}
