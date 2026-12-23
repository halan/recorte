import AppKit

extension AppController {
  func editPreview(_ panel: OverlayPanel, pixels: CGImage, scroll: ScrollMetadata? = nil) {
    let editor = Editor(panel.shot, router: self, scroll: scroll)
    guard !panel.pinned else {
      presentWindow(editor)
      return
    }
    guard panel.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      closeOverlay(panel)
      presentWindow(editor)
      return
    }

    // Let AppKit position the real window before measuring the image. The
    // viewport may include padding, a toolbar and an inspector on either side.
    editor.animationBehavior = .none
    editor.alphaValue = 0
    editor.canvas.alphaValue = 0
    presentWindow(editor)
    editor.contentView?.layoutSubtreeIfNeeded()
    let transition = PreviewTransition(
      source: panel.frame, destination: editor.imageScreenFrame, expanding: true)
    let flight = PreviewFlight(image: pixels, transition: transition)
    editor.openingFlight = flight
    closeOverlay(panel, animated: true)
    flight.start { [weak editor] in
      DispatchQueue.main.async { editor?.finishOpening() }
    }
    NSAnimationContext.runAnimationGroup { animation in
      animation.duration = PreviewTransition.duration * 0.8
      animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      editor.animator().alphaValue = 1
    }
  }

  func finishPreviewTransitions() {
    for panel in previews { panel.finishFlight() }
    for case let editor as Editor in windows.openWindows { editor.finishOpening() }
  }
}

extension Editor {
  var imageScreenFrame: CGRect {
    convertToScreen(canvas.convert(canvas.area, to: nil))
  }

  func finishOpening() {
    guard let flight = openingFlight else { return }
    openingFlight = nil
    animationBehavior = .default
    alphaValue = 1
    canvas.alphaValue = 1
    displayIfNeeded()
    flight.window.close()
  }
}
