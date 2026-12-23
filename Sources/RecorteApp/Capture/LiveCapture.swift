import AppKit
import Capture
import MacAdapters
import ScreenCaptureKit

extension CaptureTarget {
  var excludesPreviewCards: Bool {
    switch self {
    case .display, .allDisplays: return true
    case .region, .window, .selectedWindow, .launcher: return false
    }
  }
}

extension AppController {
  func captureDisplay(_ command: AppCommand, action: CaptureAction = .standard) {
    let screens = max(1, NSScreen.screens.count)
    let defaults = UserDefaults.standard
    let target: CaptureTarget
    switch command {
    case .fullscreen:
      target = .display(min(max(1, defaults.integer(forKey: "display")), screens))
    case .allDisplays: target = .allDisplays(screens)
    case .window
    where screenshots is SystemScreenCapture
      && (CaptureTimer(defaults).enabled || CollectionPolicy(defaults).application
        || CollectionPolicy(defaults).address):
      guard ensureScreenAccess() else { return }
      lastMode = command
      let selection = makeAreaPicker()
      selection.pickingWindow = true
      picker = selection
      selection.start(scrolling: false) { [weak self, weak selection] box, _ in
        guard let self, let selection, self.picker === selection else { return }
        self.picker = nil
        guard let box, let id = selection.recordingWindow else { return }
        self.captureLive(
          .selectedWindow(id: id, frame: box, omitShadow: defaults.bool(forKey: "flat")),
          action: action)
      }
      return
    case .window: target = .window(omitShadow: defaults.bool(forKey: "flat"))
    case .launcher: target = .launcher(windowID: panel?.windowNumber ?? 0)
    default: return
    }
    if command != .launcher { lastMode = command }
    captureLive(target, action: action)
  }

  func captureLive(
    _ target: CaptureTarget, ocr: Bool = false, action: CaptureAction = .standard,
    insertion: ((NSImage?) -> Void)? = nil
  ) {
    GuidedTour.shared.dismiss()
    if screenshots is SystemScreenCapture && !ensureScreenAccess() {
      insertion?(nil)
      return
    }
    shutter.cancelFlash()
    guard !busy else { insertion?(nil); return }
    let defaults = UserDefaults.standard
    let restoreIcons = desktop.isEmpty && defaults.bool(forKey: "hideIconsOnCapture")
    if restoreIcons { toggleDesktop() }
    finishPreviewTransitions()
    let delay = CaptureTimer(defaults).delay
    let request = CaptureRequest(
      target: target, sound: false,
      delay: 0, showPointer: defaults.bool(forKey: "pointer"))
    captureWork.start(.screenshot) { [self] in
      var captured: NSImage?
      defer {
        insertion?(captured)
        if restoreIcons && !desktop.isEmpty { toggleDesktop() }
      }
      do {
        // Let the selection window close without removing any existing cards.
        try await Task.sleep(for: .milliseconds(restoreIcons ? 350 : 65))
        let screens = NSScreen.screens
        let layout = screens.map(DisplayLayout.init)
        let top = screens.first?.frame.maxY ?? 0
        var regions: [(NSScreen, CGRect)] = []
        var windowFrame: CGRect?
        switch target {
        case .region(let rect):
          let source = PreviewTransition.screenRect(rect, primaryTop: top)
          if let display = screens.first(where: { $0.frame.contains(source) }) {
            regions = [(display, source)]
          }
        case .display(let number):
          if let display = screens.dropFirst(max(0, number - 1)).first {
            regions = [(display, display.frame)]
          }
        case .allDisplays: regions = screens.map { ($0, $0.frame) }
        case .selectedWindow(_, let box, _):
          windowFrame = PreviewTransition.screenRect(box, primaryTop: top)
        case .launcher, .window: break
        }

        guard await CaptureCountdown.wait(delay, over: windowFrame ?? regions.first?.1) else { return }
        guard !Task.isCancelled else { return }
        if screenshots is SystemScreenCapture {
          let granted = await screenPermission.revalidate()
          if let menu = item.menu { updateAccessHint(in: menu) }
          guard granted, !Task.isCancelled else { return }
        }
        let images: [Data]
        if screenshots is SystemScreenCapture, target.excludesPreviewCards, !regions.isEmpty,
          previews.contains(where: { !$0.pinned && $0.isVisible })
        {
          images = try await captureRegions(regions, cursor: request.showPointer, excludingPreviews: true)
        } else {
          images = try await Task.detached(priority: .userInitiated) { [screenshots] in
            try screenshots.capture(request)
          }.value
        }
        guard !Task.isCancelled else { return }
        guard !images.isEmpty else {
          explainEmptyCapture(target)
          return
        }
        if case .allDisplays(let count) = target,
          images.count != count || regions.count != count
            || layout != NSScreen.screens.map(DisplayLayout.init)
        {
          throw CocoaError(.fileReadUnknown)
        }
        for (index, data) in images.enumerated() {
          // Let each display land before the next card rearranges the stack.
          if index > 0, let last = previews.last { await last.waitForArrival() }
          guard !Task.isCancelled else { return }
          let region = regions.indices.contains(index) ? regions[index] : nil
          let screen = region?.0 ?? screens.first { $0.frame.contains(NSEvent.mouseLocation) }
          if insertion != nil {
            let scale = screen?.backingScaleFactor ?? 1
            guard let image = NSImage(captureData: data, scale: scale) else { return }
            captured = image
            let origin = region?.1 ?? PreviewTransition.fallback(for: image)
            shutter.play(in: origin)
            library.add(data, scale: scale, image: image, region: region?.1)
            if defaults.bool(forKey: "preview"),
              let card = makePreview(image, scale: scale, sourceRect: origin)
            {
              await card.waitForArrival()
            }
            return
          }
          receive(
            data, ocr: ocr, action: action, scale: screen?.backingScaleFactor ?? 1,
            sourceRect: windowFrame ?? region?.1, firstImage: index == 0)
        }
      } catch { if !Task.isCancelled { NSApp.presentError(error) } }
    }
  }

  /// Full displays omit transient previews. A deliberate area crop includes them.
  func captureRegions(_ regions: [(NSScreen, CGRect)], cursor: Bool, excludingPreviews: Bool) async throws
    -> [Data]
  {
    let content = try await SCShareableContent.excludingDesktopWindows(
      false, onScreenWindowsOnly: false)
    let ids = Set(
      previews.filter { !$0.pinned }.flatMap { panel in
        [panel.windowNumber, panel.flight?.window.windowNumber].compactMap { $0 }.filter { $0 > 0 }
          .map { CGWindowID($0) }
      })
    let excluded = excludingPreviews ? content.windows.filter { ids.contains($0.windowID) } : []
    var results = [Data]()
    for (screen, region) in regions {
      try Task.checkCancellation()
      let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      guard let display = content.displays.first(where: { $0.displayID == id?.uint32Value })
      else { throw CocoaError(.featureUnsupported) }
      let config = SCStreamConfiguration()
      config.sourceRect = CGRect(
        x: region.minX - screen.frame.minX, y: screen.frame.maxY - region.maxY,
        width: region.width, height: region.height)
      config.width = Int((region.width * screen.backingScaleFactor).rounded())
      config.height = Int((region.height * screen.backingScaleFactor).rounded())
      config.showsCursor = cursor
      let filter = SCContentFilter(display: display, excludingWindows: excluded)
      let scale = screen.backingScaleFactor
      let image = try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: config)
      try Task.checkCancellation()
      guard
        let bytes = await Task.detached(
          priority: .userInitiated, operation: { image.pngData(scale: scale) }
        )
        .value
      else { throw CocoaError(.fileWriteUnknown) }
      results.append(bytes)
    }
    return results
  }

  private func explainEmptyCapture(_ target: CaptureTarget) {
    if case .window = target { return }
    guard !(screenshots is SystemScreenCapture) || ensureScreenAccess() else { return }
    info(L("Could not complete the capture."))
  }
}

private struct DisplayLayout: Equatable {
  let id: UInt32?
  let frame: CGRect
  let scale: CGFloat

  @MainActor init(_ screen: NSScreen) {
    id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    frame = screen.frame
    scale = screen.backingScaleFactor
  }
}
