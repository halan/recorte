import AppKit
import Capture

extension AppController {
  /// Keep the intent in this callback only. No changes to repeat, previous area or capture defaults.
  func choosePrivateArea() {
    guard picker == nil, !busy, scroll == nil else { return }
    guard recorder == nil, !windows.openWindows.contains(where: { $0 is MonitorWindow }) else {
      info(L("Stop recording or close Live Pin and Capture workflow before private review."))
      return
    }
    beginSelection { $0.openPrivateArea() }
  }

  private func openPrivateArea() {
    guard recorder == nil, !windows.openWindows.contains(where: { $0 is MonitorWindow }) else { return }
    GuidedTour.shared.dismiss()
    finishPreviewTransitions()
    let selection = AreaPicker()
    selection.screenAccessLost = { [weak self] in self?.screenAccessLost() }
    let settings = UserDefaults.standard
    selection.freeze = CaptureRequest.canUseSnapshot(
      allInOne: settings.bool(forKey: "freezeArea"), delay: CaptureTimer(settings).delay,
      showPointer: settings.bool(forKey: "pointer"),
      hideDesktop: settings.bool(forKey: "hideIconsOnCapture"))
    picker = selection
    selection.start(scrolling: false) { [weak self, weak selection] box, screen in
      guard let self, let selection, self.picker === selection else { return }
      self.picker = nil
      guard let box, let screen, let top = NSScreen.screens.first?.frame.maxY,
        !box.isEmpty, self.ensureScreenAccess()
      else { return }
      let region = PreviewTransition.screenRect(box, primaryTop: top)
      guard screen.frame.contains(region) else { return }
      if selection.freeze {
        guard let crop = selection.frozenCrop else {
          info(L("Could not complete the capture."))
          return
        }
        self.showPrivateArea(crop, on: screen, region: region)
      } else {
        self.readPrivateArea(region, on: screen)
      }
    }
  }

  // Use ScreenCaptureKit directly. The ordinary command-line capture adapter stages files on disk.
  private func readPrivateArea(_ region: CGRect, on screen: NSScreen) {
    let settings = UserDefaults.standard
    let restoreIcons = desktop.isEmpty && settings.bool(forKey: "hideIconsOnCapture")
    guard !busy else { return }
    if restoreIcons { toggleDesktop() }
    captureWork.start(.screenshot) { [self] in
      defer {
        if restoreIcons && !desktop.isEmpty { toggleDesktop() }
      }
      do {
        try await Task.sleep(for: .milliseconds(restoreIcons ? 350 : 65))
        guard await CaptureCountdown.wait(CaptureTimer(settings).delay, over: region),
          !Task.isCancelled, ensureScreenAccess()
        else { return }
        var captured: CGImage?
        let gate = SelectionPreparation()
        // The activation observer holds the gate weakly during the asynchronous read.
        defer { withExtendedLifetime(gate) {} }
        let allowed = await gate.prepare(
          notifications: NSWorkspace.shared.notificationCenter,
          preflight: { self.ensureScreenAccess() },
          load: {
            let images = try await self.captureRegions(
              [(screen, region)],
              cursor: settings.bool(forKey: "pointer"), excludingPreviews: false)
            if let data = images.first { captured = NSBitmapImageRep(data: data)?.cgImage }
          }, cancel: {})
        guard allowed, !Task.isCancelled else { return }
        guard let captured else {
          info(L("Could not complete the capture."))
          return
        }
        showPrivateArea(captured, on: screen, region: region)
      } catch { return }
    }
  }

  func showPrivateArea(_ image: CGImage, on screen: NSScreen, region: CGRect) {
    let review = PrivateAreaReview(
      image, scale: screen.backingScaleFactor,
      confirmAccess: { [weak self] in self?.screenPermission.allowsDelivery() == true })
    review.scan(
      ifEnabled: UserDefaults.standard.bool(forKey: "scanPreview"), rules: privacyRules.rules)
    shutter.play(in: region)
    presentWindow(PrivateAreaWindow(review))
  }
}
