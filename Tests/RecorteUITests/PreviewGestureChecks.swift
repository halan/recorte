#if DEBUG
  import AppKit
  @testable import RecorteApp

  @MainActor
  func verifyPreviewArrival(_ controller: AppController, older: OverlayPanel) async {
    let display = older.screen!.visibleFrame
    let rect = CGRect(x: display.midX - 210, y: display.midY - 120, width: 420, height: 240)
    let count = controller.previews.count
    checkUI(controller.makePreview(older.shot, scale: 2) === older)
    checkUI(controller.previews.count == count && controller.previews.last === older)
    let pixels = dashboard(scale: 1, secondGap: 33)
    let different = NSImage(cgImage: pixels, size: .zero)
    let newest = controller.makePreview(different, scale: 2, sourceRect: rect)!
    defer { controller.closeOverlay(newest) }
    checkUI(older.isVisible && older.alphaValue == 1)
    if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      guard let flight = newest.flight else {
        checkUI(false, "Missing cutout")
        return
      }
      checkUI(flight.window.ignoresMouseEvents && newest.ignoresMouseEvents)
      checkUI(flight.transition.source == rect && flight.transition.destination == newest.frame)
      try? await Task.sleep(for: .milliseconds(100))
      if let layer = flight.pixels.presentation() {
        logQA("In-flight image bounds: " + NSStringFromRect(layer.frame))
      }
      checkUI(older.isVisible && older.alphaValue == 1)
      await expectEventually("The cutout lands on the new card") { newest.flight == nil }
      checkUI(!flight.window.isVisible)
    }
    checkUI(!newest.ignoresMouseEvents && newest.alphaValue == 1)
    for item in controller.previews { item.settleSlide() }
    let stack = controller.previews.filter {
      !$0.pinned && $0.screen == newest.screen && $0.isVisible
    }
    func verifyOrder(_ front: OverlayPanel?) {
      let numbers = (NSWindow.windowNumbers(options: []) ?? []).map(\.intValue)
      let ids = stack.map(\.windowNumber)
      let actual = numbers.filter(ids.contains)
      var expected = Array(ids.reversed())
      if let front {
        expected.removeAll { $0 == front.windowNumber }
        expected.insert(front.windowNumber, at: 0)
      }
      checkUI(actual == expected, "Expected \(expected), got \(actual)")
    }
    if let current = controller.hoveredPreview { controller.hoverPreview(current, inside: false) }
    verifyOrder(nil)
    for item in stack {
      controller.hoverPreview(item, inside: true)
      verifyOrder(item)
      controller.hoverPreview(item, inside: false)
      verifyOrder(nil)
    }
    logQA(
      "Existing previews stayed visible. Newest on top, each hover raises one card and restores the order."
    )
  }

  @MainActor
  func verifyPreviewOverflow(on screen: NSScreen) async {
    let test = AppController(screenPermission: ScreenCapturePermission(preflight: { true }))
    let menu = test.statusMenu()
    let layout = PreviewStack()
    let area = PreviewStack.layoutFrame(on: screen)
    let slots = layout.frames(count: 1000, in: area)
    for _ in 0..<(slots.count + 2) {
      let card = OverlayPanel(NSImage(size: layout.size))
      card.setFrame(slots[0], display: false)
      card.idleSeconds = 9
      test.configureGestures(for: card)
      card.orderFrontRegardless()
      test.previews.append(card)
    }
    defer { for card in test.previews { card.close() } }
    let cards = test.previews
    let top = cards.last!
    test.arrangePreviews()
    checkUI(cards.prefix(2).allSatisfy { $0.queued && !$0.isVisible && $0.idleSeconds == 0 })
    checkUI(cards.dropFirst(2).allSatisfy { $0.isVisible && $0.frame.minX == top.frame.minX })
    test.expirePreview(cards[1])
    checkUI(test.previews == cards)
    func swipe(_ delta: CGPoint, cancelled: Bool = false) {
      top.beginSwipe()
      checkUI(!top.updateSwipe(delta, allowExport: true))
      top.finishSwipe(delta, cancelled: cancelled)
    }
    swipe(CGPoint(x: 0, y: 75), cancelled: true)
    top.settleSlide()
    checkUI(top.isVisible && top.frame == slots[0])
    swipe(CGPoint(x: 0, y: top.frame.height))
    test.arrangePreviews()
    checkUI(cards.allSatisfy { $0.hiddenByUser && !$0.isVisible && !$0.tucked })
    test.menuNeedsUpdate(menu)
    checkUI(menu.commandItem(.restorePreviews)?.isHidden == false)
    test.perform(.restorePreviews)
    test.menuNeedsUpdate(menu)
    checkUI(menu.commandItem(.restorePreviews)?.isHidden == true)
    checkUI(cards.filter(\.isVisible).count == slots.count && top.isVisible)
    swipe(CGPoint(x: -top.frame.width / 2, y: 0))
    await expectEventually("A left swipe frees exactly one slot") { !test.previews.contains(top) }
    checkUI(test.previews == Array(cards.dropLast()))
    checkUI(cards[1].isVisible && !cards[1].queued && !cards[0].isVisible)
    test.menuNeedsUpdate(menu)
    checkUI(menu.commandItem(.undoDismissal)?.isHidden == false)
    test.perform(.undoDismissal)
    test.menuNeedsUpdate(menu)
    checkUI(test.previews == cards && top.isVisible && !top.departing)
    checkUI(menu.commandItem(.undoDismissal)?.isHidden == true)
    test.closeOverlay(top)
    test.closeOverlay(test.previews.last!)
    checkUI(cards[0].isVisible && !cards[0].queued)
    logQA("Single column, timeout protection, hidden stack and ordered refill OK")
  }

  @MainActor
  func verifyPreviewStack(_ controller: AppController, selected panel: OverlayPanel) async {
    let frame = panel.frame
    let screen = panel.screen!
    let stack = controller.previews.filter { !$0.pinned && !$0.queued && $0.screen == screen }
    let positions = stack.map(\.frame)
    let first = stack.last!
    let original = first.contentView
    for item in stack {
      item.display()
      guard let content = item.contentView else {
        checkUI(false)
        return
      }
      let center = CGPoint(x: content.frame.midX, y: content.frame.midY)
      let target = content.hitTest(center)
      checkUI(item.acceptsMouseMovedEvents)
      checkUI(
        content.trackingAreas.contains {
          $0.options.contains([.activeAlways, .cursorUpdate, .inVisibleRect])
        })
      checkUI(item.previewCursor(at: center) == .openHand, "Expected a grab cursor")
      checkUI(
        target is ScreenshotDrag.Handle,
        "Card center should accept drags, got \(String(describing: target))")
    }
    let centerOfCard = CGPoint(x: frame.width / 2, y: frame.height / 2)
    let move = NSEvent.mouseEvent(
      with: .mouseMoved, location: centerOfCard, modifierFlags: [], timestamp: 0,
      windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!
    let previousCursor = NSCursor.current
    NSCursor.iBeam.set()
    panel.sendEvent(move)
    let hand = NSCursor.current
    previousCursor.set()
    checkUI(hand == .openHand, "Card did not replace the text cursor")
    logQA("All visible card centers accept PNG drags and replace the text cursor")
    panel.beginSwipe()
    let diagonal = CGPoint(x: -60, y: -60)
    checkUI(!panel.updateSwipe(diagonal, allowExport: true))
    checkUI(panel.swipeDirection == .pending && panel.frame == frame)
    panel.finishSwipe(diagonal, cancelled: true)
    panel.beginSwipe()
    checkUI(panel.updateSwipe(CGPoint(x: 59, y: -31), allowExport: true))
    checkUI(panel.swipeDirection == .export && panel.frame == frame)
    for offset in [CGPoint(x: 0, y: -12), CGPoint(x: 0, y: -72)] {
      panel.beginSwipe()
      checkUI(panel.previewCursor(at: centerOfCard) == .closedHand)
      precondition(!panel.updateSwipe(offset, allowExport: true))
      checkUI(panel.swipeMeter.superlayer != nil && panel.swipeMeter.frame.width > 0)
      panel.finishSwipe(offset, cancelled: offset.y == -72)
      checkUI(panel.swipeMeter.superlayer == nil)
      panel.settleSlide()
      precondition(!panel.tucked && panel.frame == frame)
    }
    let offset = CGPoint(x: 0, y: -frame.height / 2)
    panel.beginSwipe()
    precondition(!panel.updateSwipe(offset, allowExport: true))
    panel.finishSwipe(offset)
    first.settleSlide()
    precondition(first.tucked && first.frame.height == PreviewStack.tabHeight)
    precondition(
      first.frame.minY == screen.frame.minY && screen.frame.contains(first.frame))
    let dockLevel = Int(CGWindowLevelForKey(.dockWindow))
    precondition(first.level == PreviewTab.windowLevel && first.level.rawValue > dockLevel)
    precondition(first.level.rawValue < Int(CGWindowLevelForKey(.cursorWindow)))
    let center = CGPoint(x: first.frame.midX, y: first.frame.midY)
    func windowAt(_ point: CGPoint) -> Int {
      NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
    }
    await expectEventually("The handle receives clicks in front of the Dock") {
      windowAt(center) == first.windowNumber
    }
    checkUI(windowAt(CGPoint(x: center.x, y: first.frame.minY + 1)) == first.windowNumber)
    checkUI(windowAt(CGPoint(x: center.x, y: first.frame.maxY + 1)) != first.windowNumber)
    checkUI(windowAt(CGPoint(x: first.frame.maxX + 1, y: center.y)) != first.windowNumber)
    logQA(
      "Restore tab \(first.frame) on \(screen.frame) @\(screen.backingScaleFactor)x, visible \(screen.visibleFrame), level \(first.level.rawValue), Dock \(dockLevel)"
    )
    first.setFrameOrigin(screen.visibleFrame.origin)
    controller.applicationDidChangeScreenParameters(
      Notification(name: NSApplication.didChangeScreenParametersNotification))
    precondition(
      first.frame.minY == screen.frame.minY && first.frame.minX == positions.last!.minX)
    precondition(stack.dropLast().allSatisfy { $0.tucked && !$0.isVisible })
    documentWindow(first, "preview-tab")
    let tab = first.contentView as! PreviewTab
    checkUI(first.previewCursor(at: CGPoint(x: first.frame.width / 2, y: 12)) == .pointingHand)
    let material = tab.subviews.first!
    var expectsGlass = false
    #if compiler(>=6.2)
      if #available(macOS 26.0, *) {
        expectsGlass = true
        let glass = material as! NSGlassEffectView
        checkUI(glass.style == .clear && glass.tintColor == nil)
        logQA("Clear Liquid Glass restore tab")
      }
    #endif
    if !expectsGlass {
      checkUI((material as? NSVisualEffectView)?.blendingMode == .behindWindow)
    }
    checkUI(!first.isOpaque && tab.clipsToBounds)
    checkUI(material.frame.minY < 0 && material.frame.maxY == tab.bounds.maxY)
    func mouse(_ type: NSEvent.EventType, y: CGFloat) -> NSEvent {
      NSEvent.mouseEvent(
        with: type, location: CGPoint(x: 100, y: y), modifierFlags: [], timestamp: 0,
        windowNumber: first.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    tab.mouseDown(with: mouse(.leftMouseDown, y: 5))
    tab.mouseDragged(with: mouse(.leftMouseDragged, y: 9))
    tab.mouseUp(with: mouse(.leftMouseUp, y: 9))
    precondition(first.tucked)
    tab.mouseDown(with: mouse(.leftMouseDown, y: 5))
    tab.mouseDragged(with: mouse(.leftMouseDragged, y: 30))
    precondition(!first.tucked && first.level == .floating)
    for item in stack { item.settleSlide() }
    precondition(stack.map(\.frame) == positions)
    controller.tuckPreviews(from: panel, origin: frame.origin)
    first.settleSlide()
    precondition((first.contentView as! PreviewTab).accessibilityPerformPress())
    for item in stack { item.settleSlide() }
    controller.tuckPreviews(from: panel, origin: frame.origin)
    await expectEventually("The stack collapses without slipping behind the Dock") {
      checkUI(screen.frame.contains(first.frame) && first.level == PreviewTab.windowLevel)
      return first.slideDestination == nil
    }
    let clickable = first.contentView as! PreviewTab
    clickable.mouseDown(with: mouse(.leftMouseDown, y: 15))
    clickable.mouseUp(with: mouse(.leftMouseUp, y: 15))
    logQA("Restore starts at \(first.frame) within \(screen.visibleFrame)")
    await expectEventually("Restoring the stack keeps every card above the Dock") {
      checkUI(stack.allSatisfy { $0.frame.minY >= screen.visibleFrame.minY })
      return stack.allSatisfy { $0.slideDestination == nil && $0.alphaValue == 1 }
    }
    precondition(first.contentView === original && first.level == .floating)
    precondition(stack.allSatisfy { !$0.tucked && $0.isVisible })
    precondition(stack.map(\.frame) == positions)
    logQA(
      "Preview stack short swipe, cancellation, counted tab, short and long pulls and frame restoration OK")
  }
#endif
