import SwiftUI

extension AppController {
  func preview(_ image: NSImage, pinned: Bool = false) {
    _ = makePreview(image, pinned: pinned, scale: image.pixelScale)
  }

  @discardableResult
  func makePreview(
    _ image: NSImage, pinned: Bool = false, scale captureScale: CGFloat, sourceRect: CGRect? = nil,
    scroll: ScrollMetadata? = nil
  )
    -> OverlayPanel?
  {
    if let existing = existingPreview(for: image) {
      revealPreview(existing, pinned: pinned)
      return existing
    }
    // Reopening a recently dismissed capture must preserve any privacy cover.
    if let recent = dismissedPreview, recent.recordingURL == nil,
      recent.shot === image || library.sameCapture(image, recent.sourceImage)
    {
      undoDismissal()
      revealPreview(recent, pinned: pinned)
      return recent
    }
    let w = OverlayPanel(image)
    w.captureScale = captureScale
    w.pinned = pinned
    if pinned { w.level = .statusBar }
    let prefs = UserDefaults.standard
    let layout = PreviewStack(defaults: prefs)
    let scale = layout.size.width / PreviewStack.defaultWidth
    guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let fit = min(240 * scale / image.size.width, 160 * scale / image.size.height)
    let thumbnail = layout.size
    let pinSize = CGSize(
      width: max(164, image.size.width * fit), height: max(120, image.size.height * fit))
    let scan = PrivacyScan(cg, book: privacyRules)
    w.privacyScan = scan
    if prefs.bool(forKey: "scanPreview") { scan.start() }
    let view = NSHostingView(
      rootView: Quick(image: image, pinned: pinned, scan: scan) { [weak self, weak w] action in
        guard let self, let w else { return }
        switch action {
        case .focus, .unfocus: self.hoverPreview(w, inside: action == .focus)
        case .tuck: self.tuckPreviews(from: w, origin: w.frame.origin)
        case .cover:
          guard scan.coverPreview() else {
            NSSound.beep()
            return
          }
          w.shot = NSImage(cgImage: scan.previewPixels, size: image.size)
        case .restoreSource:
          w.shot = image
          scan.restorePreview()
        case .privacy:
          if scan.coveredPreview != nil {
            self.review(scan.previewPixels, scale: captureScale)
          } else {
            self.openPrivacyReview(scan, scale: captureScale)
          }
        case .sendToAI: self.openAIShare(scan.previewPixels, scale: w.captureScale)
        case .recognize: self.recognize(w.shot)
        case .pin:
          self.hoverPreview(w, inside: false)
          w.finishFlight()
          w.settleSlide()
          w.pinned.toggle()
          if let host = w.contentView as? NSHostingView<Quick> {
            host.rootView.pinned = w.pinned
          }
          w.level = w.pinned ? .statusBar : .floating
          if w.pinned {
            w.setContentSize(pinSize)
            w.resizeImage(2)
          } else {
            w.alphaValue = 1
            w.setContentSize(thumbnail)
          }
          self.arrangePreviews()
        case .copy:
          NSPasteboard.general.clearContents()
          guard NSPasteboard.general.writeObjects([w.shot]) else {
            NSSound.beep()
            return
          }
          if !w.pinned { self.closeOverlay(w) }
        case .save: self.saveOverlays([w], option: NSEvent.modifierFlags.contains(.option))
        case .zoomIn: w.resizeImage(1.25)
        case .zoomOut: w.resizeImage(0.8)
        case .opacity: w.alphaValue = w.alphaValue < 1 ? 1 : 0.5
        case .share:
          NSSharingServicePicker(items: [w.shot]).show(
            relativeTo: w.contentView!.bounds, of: w.contentView!, preferredEdge: .maxY)
        case .dismiss: self.closeOverlay(w)
        case .annotate:
          // A covered preview must never reopen the original strips.
          self.editPreview(w, pixels: scan.previewPixels, scroll: w.shot === image ? scroll : nil)
        }
      })
    view.sizingOptions = []
    w.contentView = view
    w.setContentSize(pinned ? pinSize : thumbnail)
    presentPreview(w, image: cg, sourceRect: sourceRect)
    return w
  }

  private func existingPreview(for image: NSImage) -> OverlayPanel? {
    previews.first { panel in
      guard panel.recordingURL == nil else { return false }
      return panel.shot === image || library.sameCapture(image, panel.sourceImage)
    }
  }

  private func revealPreview(_ panel: OverlayPanel, pinned: Bool) {
    guard !panel.exporting, panel.swipeOrigin == nil else { return }
    // Cancel an in-flight dismissal before the source can be shown without its cover.
    if panel.departing {
      panel.slideDestination = nil
      panel.settleSlide()
      panel.departing = false
      panel.alphaValue = 1
    }
    if panel.tucked || panel.queued { restorePreviews(on: panel.stackScreen) }
    if panel.queued, let screen = panel.stackScreen {
      panel.setFrameOrigin(
        PreviewStack().frames(count: 1, in: PreviewStack.layoutFrame(on: screen))[0].origin)
    }
    panel.finishFlight()
    panel.settleSlide()
    panel.idleSeconds = 0
    hoveredPreview = nil
    previews.removeAll { $0 === panel }
    previews.append(panel)
    if panel.pinned != pinned, let host = panel.contentView as? NSHostingView<Quick> {
      host.rootView.perform(.pin)
    }
    panel.pause = nil
    panel.orderFrontRegardless()
    arrangePreviews(animated: true)
  }

  /// Keep the actual view, including privacy covers and video edit state.
  /// Only explicit gestures use this one-slot, in-memory undo buffer.
  func dismissWithUndo(_ panel: OverlayPanel) {
    guard previews.contains(panel), !panel.pinned, !panel.tucked else { return }
    dismissal.remember(panel)
    if hoveredPreview === panel { hoveredPreview = nil }
    panel.finishFlight()
    panel.settleSlide()
    panel.expiryTimer?.invalidate()
    panel.orderOut(nil)
    previews.removeAll { $0 === panel }
    arrangePreviews(animated: true)
  }

  func undoDismissal() {
    guard let panel = dismissal.take() else { return }
    if let existing = existingPreview(for: panel.sourceImage) {
      panel.close()
      revealPreview(existing, pinned: existing.pinned)
      return
    }
    panel.departing = false
    panel.alphaValue = 1
    panel.idleSeconds = 0
    presentPreview(panel, image: nil, sourceRect: nil)
  }

  func configureGestures(for panel: OverlayPanel) {
    panel.onDismiss = { [weak self, weak panel] in
      if let panel { self?.dismissWithUndo(panel) }
    }
    panel.onHide = { [weak self, weak panel] origin in
      if let panel { self?.hidePreviews(from: panel, origin: origin) }
    }
    panel.onTuck = { [weak self, weak panel] origin in
      if let panel { self?.tuckPreviews(from: panel, origin: origin) }
    }
  }

  func presentPreview(_ w: OverlayPanel, image cg: CGImage?, sourceRect: CGRect?) {
    w.expiryTimer?.invalidate()
    configureGestures(for: w)
    let pinned = w.pinned
    let prefs = UserDefaults.standard
    let layout = PreviewStack(defaults: prefs)
    let target =
      prefs.bool(forKey: "activeScreen")
      ? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
      : NSScreen.screens.first
    let screen = target ?? NSScreen.screens[0]
    if !pinned { restorePreviews(on: screen) }
    let r = PreviewStack.layoutFrame(on: screen)
    w.setFrameOrigin(layout.frames(count: 1, in: r)[0].origin)
    if pinned { w.resizeImage(2) }
    let seconds = prefs.double(forKey: "previewTimeout")
    if seconds > 0 {
      w.expiryTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self, weak w] t in
        guard let self, let w else { t.invalidate(); return }
        MainActor.assumeIsolated {
          if !self.previews.contains(w) || w.saveFailed {
            w.expiryTimer?.invalidate()
            return
          }
          if self.picker != nil || self.busy || NSApp.modalWindow != nil || w.automaticSavePending || w.tucked
            || w.departing
            || GuidedTour.shared.owner === w || w.queued || w.swipeOrigin != nil
            || w.exporting || !w.isVisible
            || w.level != .floating
            || w.frame.contains(NSEvent.mouseLocation)
            || NSEvent.pressedMouseButtons != 0
          {
            w.idleSeconds = 0
            return
          }
          w.idleSeconds += 0.5
          if w.idleSeconds >= seconds {
            w.expiryTimer?.invalidate()
            self.expirePreview(w)
          }
        }
      }
    }
    previews.append(w)
    if let cg, let sourceRect, !sourceRect.isEmpty,
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    {
      arrangePreviews(animated: true)
      w.arrive(from: sourceRect, image: cg)
      restorePreviewOrder(on: screen)
    } else {
      w.orderFrontRegardless()
      arrangePreviews()
    }
  }
}

@MainActor
final class PreviewDismissal {
  private(set) var panel: OverlayPanel?
  private var expiry: Task<Void, Never>?

  func remember(_ next: OverlayPanel, for duration: Duration = .seconds(10)) {
    take()?.close()
    panel = next
    expiry = Task { [weak self] in
      do { try await Task.sleep(for: duration) } catch { return }
      guard !Task.isCancelled else { return }
      self?.take()?.close()
    }
  }

  func take() -> OverlayPanel? {
    defer { panel = nil; expiry?.cancel(); expiry = nil }
    return panel
  }
}
