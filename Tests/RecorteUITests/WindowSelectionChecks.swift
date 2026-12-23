#if DEBUG
  import AppKit
  @testable import RecorteApp

  @MainActor
  func verifyWindowSelection() async {
    let bounds = CGRect(x: 0, y: 0, width: 778, height: 465)
    let target = bounds.insetBy(dx: 80, dy: 80)
    let sample = NSWindow(
      contentRect: target, styleMask: .borderless, backing: .buffered, defer: false)
    sample.isReleasedWhenClosed = false
    let document = markerSample()
    let content = NSImageView(frame: CGRect(origin: .zero, size: target.size))
    content.image = document
    content.imageScaling = .scaleAxesIndependently
    sample.contentView = content
    sample.animationBehavior = .none
    sample.center()
    sample.orderFrontRegardless()
    sample.display()
    defer { sample.close() }
    let panel = RegionWindow(
      contentRect: sample.frame.insetBy(dx: -80, dy: -80),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.animationBehavior = .none
    panel.isReleasedWhenClosed = false
    panel.hasShadow = false
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    let view = RegionView(frame: bounds)
    panel.contentView = view
    let id = CGWindowID(sample.windowNumber)
    view.recordableWindows = [(id, target)]
    view.choosingWindow = true
    let center = CGPoint(x: target.midX, y: target.midY)
    // The real pointer can move while waiting for WindowServer. Only drive this panel
    // with the fixture's coordinates, including its explicit display exit below.
    let number = panel.windowNumber
    let monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .mouseExited]) {
      $0.windowNumber == number ? nil : $0
    }
    defer { if let monitor { NSEvent.removeMonitor(monitor) } }
    view.highlightWindow(at: center)
    panel.orderFrontRegardless()
    defer { panel.close() }
    panel.display()
    func recipient(_ point: CGPoint) -> Int {
      NSWindow.windowNumber(at: panel.convertPoint(toScreen: point), belowWindowWithWindowNumber: 0)
    }
    let outside = CGPoint(x: 32, y: 32)
    await expectEventually("The window selector is visible") {
      recipient(outside) == panel.windowNumber
    }
    checkUI(view.box == target && view.selectedRecordingWindow == id)
    let bitmap = view.bitmapImageRepForCachingDisplay(in: bounds)!
    view.cacheDisplay(in: bounds, to: bitmap)
    let alpha = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)!.alphaComponent
    logQA(
      "Window picker center alpha \(alpha), picker receives center \(recipient(center) == panel.windowNumber)"
    )
    checkUI(recipient(center) == panel.windowNumber, "The click must not pass through the highlight")
    checkUI(alpha > 0 && alpha < 0.025, "The highlight must stay nearly transparent")
    for x in [target.minX + 4, target.maxX - 4] {
      for y in [target.minY + 4, target.maxY - 4] {
        checkUI(recipient(CGPoint(x: x, y: y)) == panel.windowNumber)
      }
    }

    // Composite only the synthetic document and the actual selector. Never read the display.
    let output = view.bitmapImageRepForCachingDisplay(in: bounds)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
    NSGradient(starting: .systemIndigo, ending: .systemTeal)!.draw(in: bounds, angle: 35)
    document.draw(in: target)
    NSGraphicsContext.current!.cgContext.draw(bitmap.cgImage!, in: bounds)
    NSGraphicsContext.restoreGraphicsState()
    try! output.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent("window-selection.png"))

    var results = [CGRect?]()
    view.finish = { results.append($0) }
    func mouse(_ kind: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
      NSEvent.mouseEvent(
        with: kind, location: point, modifierFlags: [], timestamp: 0,
        windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    func key(_ code: UInt16, _ text: String) {
      view.keyDown(
        with: NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
          windowNumber: panel.windowNumber, context: nil, characters: text,
          charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!)
    }
    view.mouseMoved(with: mouse(.mouseMoved, outside))
    key(36, "\r")
    checkUI(view.selectedRecordingWindow == nil && results.isEmpty)
    view.mouseMoved(with: mouse(.mouseMoved, center))
    view.mouseExited(
      with: NSEvent.enterExitEvent(
        with: .mouseExited, location: outside, modifierFlags: [], timestamp: 0,
        windowNumber: panel.windowNumber, context: nil, eventNumber: 2, trackingNumber: 1, userData: nil)!)
    key(36, "\r")
    checkUI(view.box.isEmpty && view.selectedRecordingWindow == nil && results.isEmpty)
    view.mouseMoved(with: mouse(.mouseMoved, center))
    view.mouseDown(with: mouse(.leftMouseDown, center))
    view.mouseUp(with: mouse(.leftMouseUp, center))
    checkUI(results == [target] && view.selectedRecordingWindow == id)
    results.removeAll()
    key(36, "\r")
    checkUI(results == [target] && view.selectedRecordingWindow == id)
    results.removeAll()
    key(53, "\u{1b}")
    checkUI(results == [nil])
    logQA("Window picker hit testing, display exit, target recovery, one click, window ID, Return and Esc OK")
  }
#endif
