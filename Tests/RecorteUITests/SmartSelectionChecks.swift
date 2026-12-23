#if DEBUG
  import AppKit
  import Capture
  import MacAdapters
  @testable import RecorteApp

  @MainActor
  func verifySmartSelection(in panel: RegionWindow, view: RegionView, image: CGImage) async
    -> CGRect
  {
    let defaults = UserDefaults.standard
    let prior = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    var prefs = prior
    prefs["captureSnap"] = true
    prefs["scrollSnap"] = true
    defaults.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
    defer {
      defaults.setVolatileDomain(prior, forName: UserDefaults.argumentDomain)
      view.smart.clear(reset: true)
      view.smart.lookup = nil
      view.smartEnabled = false
      view.startScroll = nil
      view.finish = nil
      view.resetSelection()
    }
    await verifySelectionLayouts()
    let frame = MessageFixture.screen
    let crop = MessageFixture.viewport
    let body = CGRect(
      x: crop.minX, y: frame.height - crop.maxY, width: crop.width, height: crop.height)
    let line = CGRect(x: body.minX + 8, y: body.maxY - 43, width: 375, height: 38)
    let point = CGPoint(x: line.minX + 30, y: line.midY)
    func key(_ code: UInt16, _ text: String = "", _ flags: NSEvent.ModifierFlags = []) {
      view.keyDown(
        with: NSEvent.keyEvent(
          with: .keyDown, location: point, modifierFlags: flags, timestamp: 0,
          windowNumber: panel.windowNumber, context: nil, characters: text,
          charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!)
    }
    func mouse(_ type: NSEvent.EventType, _ at: CGPoint, _ flags: NSEvent.ModifierFlags = [])
      -> NSEvent
    {
      NSEvent.mouseEvent(
        with: type, location: at, modifierFlags: flags, timestamp: 0,
        windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    let lines = await SelectionGeometryReader.text(in: image, size: frame.size)
    checkUI(lines.contains { $0.contains(point) }, "Vision located the heading independently")
    view.smartEnabled = true
    view.freeze = true
    view.snapshot = image
    view.hover(at: point)
    // Real Vision geometry on the frozen fixture, without an AX provider.
    await expectEventually("Native hover finds the heading without Accessibility") {
      view.highlighted?.contains(point) == true
    }
    view.smart.clear(reset: true)
    // The mock app supplies geometry only, just as an accessible scroll view would.
    view.smart.lookup = { _ in [line, body, body.insetBy(dx: -18, dy: -16)] }
    view.hover(at: point)
    await expectEventually("Nested target path") { view.smart.hasLevels }
    for _ in 0..<8 where view.highlighted != body { key(48, "\t") }
    checkUI(view.highlighted == body)
    key(48, "\t", .shift)
    checkUI(view.highlighted != body)
    key(126)
    checkUI(view.highlighted == body)
    key(125)
    key(48, "\t")
    let rep = view.bitmapImageRepForCachingDisplay(in: frame)!
    view.cacheDisplay(in: frame, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent("smart-selection.png"))
    var scroll: CGRect?
    view.startScroll = { scroll = $0 }
    key(1, "s")
    checkUI(scroll == body)
    var clicked: CGRect?
    view.finish = { clicked = $0 }
    view.mouseDown(with: mouse(.leftMouseDown, point))
    view.mouseUp(with: mouse(.leftMouseUp, point))
    checkUI(clicked == body)
    checkUI(view.frozenOutput(in: clicked!)?.width == Int(crop.width))
    view.resetSelection()
    view.scrolling = true
    scroll = nil
    clicked = nil
    view.hover(at: point)
    await expectEventually("Scrolling viewport under pointer") { view.smart.hasLevels }
    for _ in 0..<8 where view.highlighted != body { key(48, "\t") }
    checkUI(view.highlighted == body)
    checkUI(view.smartHint == L("Click to scroll"))
    view.mouseDown(with: mouse(.leftMouseDown, point))
    view.mouseUp(with: mouse(.leftMouseUp, point))
    checkUI(scroll == body && clicked == nil && view.scrollAnchor(in: body) == point)
    view.scrolling = false
    view.resetSelection()
    view.hover(at: point)
    await expectEventually("New selection") { view.highlighted != nil }
    let end = CGPoint(x: point.x + 143, y: point.y - 92)
    view.mouseDown(with: mouse(.leftMouseDown, point, .option))
    view.mouseDragged(with: mouse(.leftMouseDragged, end, .option))
    view.mouseUp(with: mouse(.leftMouseUp, end, .option))
    checkUI(clicked == CGRect(x: point.x, y: end.y, width: 143, height: 92))
    key(53)
    checkUI(clicked == nil)
    logQA("Smart selection, nesting, scroll bounds, click, Option drag and Esc OK")
    return scroll!
  }

  @MainActor
  private func verifySelectionLayouts() async {
    let defaults = UserDefaults.standard
    let original = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    defer { defaults.setVolatileDomain(original, forName: UserDefaults.argumentDomain) }
    for width in [360, 840] {
      let frame = CGRect(x: 0, y: 0, width: width, height: 480)
      let panel = RegionWindow(
        contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
      panel.isReleasedWhenClosed = false
      let view = RegionView(frame: frame)
      panel.contentView = view
      view.smartEnabled = true
      view.freeze = true
      var options = original
      options["magnifier"] = false
      options["guides"] = true
      options[CaptureTimer.enabledKey] = false
      defaults.setVolatileDomain(options, forName: UserDefaults.argumentDomain)
      let narrow = width == 360
      let offset = narrow ? 232 : 0
      let card = CGRect(x: 294 - offset, y: 132, width: 236, height: 192)
      view.snapshot = dashboard(scale: 2, secondGap: 24).cropping(
        to: CGRect(x: offset * 2, y: 0, width: width * 2, height: 960))!
      defer {
        view.smart.clear(reset: true)
        panel.close()
      }
      func save(_ name: String) {
        let rep = view.bitmapImageRepForCachingDisplay(in: frame)!
        view.cacheDisplay(in: frame, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(
          to: dir.appendingPathComponent(name + ".png"))
      }
      if narrow {
        view.smart.lookup = { _ in [card, card.insetBy(dx: -18, dy: -28)] }
        view.hover(at: CGPoint(x: card.midX, y: card.midY))
        await expectEventually("Compact nested selector") { view.smart.hasLevels }
        save("smart-compact")
      } else {
        view.hover(at: CGPoint(x: card.midX, y: card.midY))
        await expectEventually("Detect dashboard card from pixels") { view.highlighted == card }
        checkUI(view.frozenOutput(in: card)?.width == 472)
        view.smart.clear(reset: true)
        view.box = card
        view.pointer = CGPoint(x: card.maxX, y: card.minY)
        save("selection-card")
        options["magnifier"] = true
        defaults.setVolatileDomain(options, forName: UserDefaults.argumentDomain)
        save("magnifier-card")
      }
    }
  }
#endif
