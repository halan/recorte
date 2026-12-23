#if DEBUG
  import AppKit
  import Capture
  import ImageEditing
  import MacAdapters
  import SwiftUI
  @testable import RecorteApp

  @MainActor
  func verifyPermissionPrompt() {
    var requests = 0
    var granted = false
    weak var owner: AppController?
    let access = ScreenCapturePermission(preflight: { granted })
    access.guide = { panes in
      checkUI(owner?.picker == nil && owner?.scroll == nil && owner?.recorder == nil)
      if panes.contains(.accessibility) { return }
      requests += 1
      checkUI(panes == [.screen] && owner?.screenPermission.isRequesting == true)
      _ = owner?.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
    }
    let test = AppController(screenPermission: access, privacyRules: PrivacyRuleBook())
    owner = test
    test.item.menu = NSMenu()
    defer { NSStatusBar.system.removeStatusItem(test.item) }
    // Simulate revocation between the first permission check and the system read.
    granted = true
    test.perform(.record)
    let preparing = test.picker!
    let panels = preparing.windows
    checkUI(!panels.isEmpty && panels.allSatisfy { !$0.isVisible && !$0.isKeyWindow })
    granted = false
    preparing.screenAccessLost?()
    checkUI(test.item.button?.toolTip == L("Enable screen recording for Recorte."))
    checkUI(preparing.isFinished && preparing.windows.isEmpty && test.picker == nil)
    checkUI(panels.allSatisfy { !$0.isVisible && !$0.isKeyWindow })
    let session = ScrollSession()
    session.count = 1
    session.authorizeAuto = { false }
    session.onClose = { [weak test] in test?.scroll = nil }
    test.scroll = session
    let key = NSApp.keyWindow
    session.toggleAuto()
    checkUI(!session.closed && test.scroll === session && !session.automatic)
    checkUI(NSApp.keyWindow === key && session.needsAccessibility)
    access.requestScrollingAccess()
    checkUI(session.closed && test.scroll == nil)
    let reviewing = ScrollSession()
    reviewing.onClose = { [weak test] in test?.scroll = nil }
    reviewing.reviewWindow = ScrollReviewWindow(
      contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: .titled,
      backing: .buffered, defer: false)
    test.scroll = reviewing
    access.requestScrollingAccess()
    checkUI(reviewing.closed && reviewing.reviewWindow == nil && test.scroll == nil)
    let modal = NSApp.modalWindow
    for command in [
      AppCommand.area, .privateArea, .copyArea, .annotateArea, .saveArea, .pinArea, .previous,
      .text, .allInOne, .window, .record, .fullscreen, .allDisplays,
    ] {
      let before = requests
      test.perform(command)
      checkUI(requests == before + 1, "Every denied command opens its hub once")
      checkUI(!test.busy && test.picker == nil && test.scroll == nil && test.recorder == nil)
    }
    checkUI(!access.isRequesting && test.panel == nil)
    test.captureLive(.display(1))
    test.startRuler()
    test.startScrolling()
    test.record(
      selection: CGRect(x: 0, y: 0, width: 100, height: 100), screen: NSScreen.screens[0],
      window: nil, mode: .video)
    let total = requests
    checkUI(total == 18 && test.item.menu?.items.count == 1 && NSApp.modalWindow === modal)
    checkUI(!test.busy && test.recorder == nil && test.scroll == nil && test.picker == nil)
    checkUI(test.item.button?.toolTip == L("Enable screen recording for Recorte."))
    test.menuNeedsUpdate(test.item.menu!)
    checkUI(requests == total && test.item.menu?.items.count == 1)
    granted = true
    test.menuNeedsUpdate(test.item.menu!)
    checkUI(test.item.menu?.items.isEmpty == true && test.item.button?.toolTip == "Recorte")
    checkUI(test.picker == nil && !test.busy)
    checkUI(test.ensureScreenAccess() && test.item.menu?.items.isEmpty == true && requests == total)
    verifyRestrictedCapture(test)
    logQA(
      "Simulated denial across capture, ruler, scrolling and video always opens the hub first"
    )
  }

  @MainActor
  private func verifyRestrictedCapture(_ controller: AppController) {
    let clipboard = NSPasteboard.general.changeCount
    let area = CGRect(x: 10, y: 20, width: 100, height: 60)
    controller.lastRect = area
    controller.lastSelection = area
    let previous = controller.lastMode
    let count = controller.library.shots.count
    controller.perform(.privateArea)
    let picker = controller.picker!
    checkUI(picker.rememberSelection == nil && picker.switchCommand == nil && !picker.smartEnabled)
    picker.windows.first?.dismiss?()
    checkUI(controller.picker == nil && controller.lastRect == area && controller.lastSelection == area)
    let source = MessageFixture().screenshot(offset: 0)
    controller.showPrivateArea(source, on: NSScreen.screens[0], region: area)
    let window = controller.windows.openWindows.last as! PrivateAreaWindow
    checkUI(controller.previews.isEmpty && controller.library.shots.count == count)
    for command in [AppCommand.record, .area, .scrolling, .workflow, .livePin] {
      controller.perform(command)
      checkUI(controller.picker == nil && controller.scroll == nil && controller.recorder == nil)
    }
    for key in ["c", "s", "x", "p"] {
      let event = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command,
        timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
        charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!
      checkUI(window.performKeyEquivalent(with: event))
    }
    controller.screenPermission.requestScrollingAccess()
    checkUI(window.review.source == nil && controller.windows.openWindows.isEmpty)
    checkUI(controller.library.shots.count == count && controller.previews.isEmpty)
    checkUI(
      controller.lastRect == area && controller.lastSelection == area && controller.lastMode == previous)
    checkUI(NSPasteboard.general.changeCount == clipboard)
    logQA("Private review preserves the clipboard, earlier selection and Collection")
  }

  @MainActor
  func verifyCapture(_ controller: AppController) {
    controller.perform(.history)
    let collection = controller.collectionWindow!
    collection.orderOut(nil)
    controller.perform(.area)
    let panels = controller.picker!.windows
    checkUI(
      !panels.isEmpty
        && panels.allSatisfy {
          $0.styleMask.contains(.nonactivatingPanel) && !$0.hidesOnDeactivate
            && $0.level.rawValue < NSWindow.Level.screenSaver.rawValue
            && $0.animationBehavior == .none && !$0.hasShadow && $0.collectionBehavior.contains(.stationary)
        })
    checkUI(panels.map(\.frame) == NSScreen.screens.map(\.frame))
    _ = controller.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
    checkUI(!collection.isVisible && !collection.isKeyWindow)
    panels.first?.dismiss?()
    checkUI(controller.picker == nil && !collection.isVisible)
    logQA("Nonactivating area picker, Collection stays hidden through reopen and cancellation")
    controller.perform(.allInOne)
    if let view = controller.picker?.windows.first?.contentView as? RegionView {
      precondition(!view.subviews.isEmpty)
      func select(_ from: CGPoint, _ to: CGPoint) {
        func mouse(_ kind: NSEvent.EventType, _ p: CGPoint) -> NSEvent {
          NSEvent.mouseEvent(
            with: kind, location: p, modifierFlags: [], timestamp: 0,
            windowNumber: view.window!.windowNumber, context: nil, eventNumber: 0,
            clickCount: 1, pressure: 1)!
        }
        view.mouseDown(with: mouse(.leftMouseDown, from))
        view.mouseDragged(with: mouse(.leftMouseDragged, to))
        view.mouseUp(with: mouse(.leftMouseUp, to))
      }
      view.resetSelection()
      select(CGPoint(x: 100, y: 100), CGPoint(x: 500, y: 350))
      precondition(view.reviewing && view.box == CGRect(x: 100, y: 100, width: 400, height: 250))
      select(CGPoint(x: 500, y: 350), CGPoint(x: 540, y: 360))
      select(CGPoint(x: 300, y: 200), CGPoint(x: 320, y: 210))
      precondition(view.box == CGRect(x: 120, y: 110, width: 440, height: 260))
      let toolbar = view.subviews.last!
      precondition(toolbar.frame.width > 200 && view.bounds.contains(toolbar.frame))
      logQA("Selection review, resize and move OK")
      view.keyDown(
        with: NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [],
          timestamp: 0, windowNumber: view.window!.windowNumber, context: nil, characters: "\u{1b}",
          charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!)
      precondition(controller.picker == nil)
      logQA("Capture Tools overlay and cancel OK")
    } else {
      preconditionFailure("Missing selection overlay")
    }
    controller.perform(.preferences)
    logQA("Settings OK")
    controller.perform(.record)
    checkUI(controller.picker?.recording == true)
    if let view = controller.picker?.windows.first?.contentView as? RegionView {
      checkUI(view.recordAction != nil)
      view.box = CGRect(x: 120, y: 360, width: 314, height: 181)
      view.review()
      checkUI(view.reviewing)
      view.finish?(nil)
      checkUI(controller.picker == nil && controller.recorder == nil)
      let options = host(
        RecordingOptions(width: "314", height: "181", limit: CGSize(width: 1000, height: 700)) {
          _, _ in
        }, L("Recording"))
      documentWindow(options, "recording-controls")
      options.close()
      // Use the app's own settings window as the target on a synthetic desktop.
      let windowHeight = options.frame.height
      let demoRect = CGRect(x: 195, y: 152, width: 410, height: windowHeight)
      let frame = CGRect(x: 0, y: 0, width: 800, height: windowHeight + 216)
      let demo = RegionWindow(
        contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
      demo.isReleasedWhenClosed = false
      demo.isOpaque = false
      demo.backgroundColor = .clear
      let overlay = RegionView(frame: frame)
      demo.contentView = overlay
      let target = NSImage(contentsOf: dir.appendingPathComponent("recording-controls.png"))!
      let desktop = overlay.bitmapImageRepForCachingDisplay(in: frame)!
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: desktop)
      NSGradient(
        starting: NSColor(srgbRed: 0.23, green: 0.14, blue: 0.62, alpha: 1),
        ending: NSColor(srgbRed: 0.07, green: 0.78, blue: 0.93, alpha: 1))!.draw(
          in: frame, angle: 35)
      let shadow = NSShadow()
      shadow.shadowBlurRadius = 22
      shadow.shadowOffset = CGSize(width: 0, height: -6)
      shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
      shadow.set()
      target.draw(in: demoRect)
      NSGraphicsContext.restoreGraphicsState()
      overlay.snapshot = desktop.cgImage
      func captureStage(_ name: String, view: NSView? = nil) {
        let overlay = view ?? overlay
        overlay.layoutSubtreeIfNeeded()
        let layer = overlay.bitmapImageRepForCachingDisplay(in: frame)!
        overlay.cacheDisplay(in: frame, to: layer)
        let output = overlay.bitmapImageRepForCachingDisplay(in: frame)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
        let context = NSGraphicsContext.current!.cgContext
        context.draw(desktop.cgImage!, in: frame)
        context.draw(layer.cgImage!, in: frame)
        NSGraphicsContext.restoreGraphicsState()
        try! output.representation(using: .png, properties: [:])!.write(
          to: dir.appendingPathComponent(name + ".png"))
      }
      let shade = RecordingShadeView(frame: frame)
      shade.update(opening: demoRect.insetBy(dx: -35, dy: -20), stopButton: .zero)
      demo.contentView = shade
      captureStage("recording-desktop", view: shade)
      demo.contentView = overlay
      verifyRecordingOverlay()
      overlay.box = demoRect
      overlay.pointer = CGPoint(x: 605, y: 152)
      let prefs = UserDefaults.standard
      let stored = prefs.persistentDomain(forName: Bundle.main.bundleIdentifier!)?["magnifier"]
      prefs.removeObject(forKey: "magnifier")
      checkUI(!prefs.bool(forKey: "magnifier"))
      captureStage("selection-default")
      prefs.set(true, forKey: "magnifier")
      captureStage("magnifier")
      prefs.set(stored, forKey: "magnifier")
      checkUI(
        !FileManager.default.contentsEqual(
          atPath: dir.appendingPathComponent("selection-default.png").path,
          andPath: dir.appendingPathComponent("magnifier.png").path))
      logQA("Magnifier off by default and available on demand")
      overlay.box = demoRect.insetBy(dx: -35, dy: -20)
      overlay.review()
      captureStage("selection")
      let timerKey = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: demo.windowNumber, context: nil, characters: "t",
        charactersIgnoringModifiers: "t", isARepeat: false, keyCode: 17)!
      let selection = overlay.box
      let timerBefore = CaptureTimer().enabled
      overlay.keyDown(with: timerKey)
      checkUI(CaptureTimer().enabled != timerBefore && overlay.box == selection && overlay.reviewing)
      overlay.review()
      captureStage("timer")
      overlay.keyDown(with: timerKey)
      checkUI(CaptureTimer().enabled == timerBefore && overlay.box == selection && overlay.reviewing)
      logQA("T toggles the timer in place without losing the selection")
      let bar = overlay.subviews.last!.frame.insetBy(dx: 6, dy: 6)
      logQA("Capture controls: " + String(describing: bar))
      precondition(
        bar.size.width <= overlay.bounds.width && bar.height == CaptureToolbarLayout.height
          && abs(bar.midX - overlay.box.midX) < 1)
      precondition(abs(overlay.box.minY - bar.maxY - 37.5) <= 0.5)
      overlay.resetSelection()
      let toggle = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: demo.windowNumber, context: nil, characters: "g",
        charactersIgnoringModifiers: "g",
        isARepeat: false, keyCode: 5)!
      let before = UserDefaults.standard.bool(forKey: "captureSnap")
      overlay.keyDown(with: toggle)
      precondition(UserDefaults.standard.bool(forKey: "captureSnap") != before)
      captureStage(before ? "snap-off" : "snap-on")
      overlay.keyDown(with: toggle)
      precondition(UserDefaults.standard.bool(forKey: "captureSnap") == before)
      captureStage(before ? "snap-on" : "snap-off")
      overlay.ruler = true
      func dragEvent(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
        NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: .option, timestamp: 0,
          windowNumber: demo.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
      }
      overlay.mouseDown(with: dragEvent(.leftMouseDown, demoRect.origin))
      overlay.mouseDragged(
        with: dragEvent(.leftMouseDragged, CGPoint(x: demoRect.maxX, y: demoRect.maxY)))
      captureStage("ruler")
      let edge = EdgeMap(desktop.cgImage!, width: frame.width)!
      let snapped = edge.snap(CGPoint(x: demoRect.minX + 3, y: demoRect.midY))
      precondition(abs(snapped.x - demoRect.minX) <= 2)
      logQA("Snap verified on the sample window")
      demo.close()

      // Exercise the real delivery path with a synthetic frame only.
      let defaults = UserDefaults.standard
      let domain = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
      var testDomain = domain
      let originalSnap = defaults.bool(forKey: "captureSnap")
      defaults.set(false, forKey: "captureSnap")
      defer { defaults.set(originalSnap, forKey: "captureSnap") }
      testDomain["history"] = true
      testDomain["autoSave"] = false
      testDomain["autoCopy"] = false
      defaults.setVolatileDomain(testDomain, forName: UserDefaults.argumentDomain)
      defer { defaults.setVolatileDomain(domain, forName: UserDefaults.argumentDomain) }
      controller.perform(.allInOne)
      let picker = controller.picker!
      let area = picker.windows.first!.contentView as! RegionView
      let source = area.bitmapImageRepForCachingDisplay(in: area.bounds)!
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: source)
      NSColor.black.setFill()
      area.bounds.fill()
      let sampleRect = CGRect(x: 23, y: 42, width: 640, height: 360)
      NSColor.white.setFill()
      sampleRect.fill()
      NSColor.red.setFill()
      CGRect(x: 23, y: 401, width: 640, height: 1).fill()
      NSGraphicsContext.restoreGraphicsState()
      area.freeze = true
      area.snapshot = source.cgImage!
      let baseline = NSBitmapImageRep(data: source.representation(using: .png, properties: [:])!)!
      func event(_ type: NSEvent.EventType, _ point: CGPoint) -> NSEvent {
        NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: [], timestamp: 0,
          windowNumber: area.window!.windowNumber, context: nil, eventNumber: 1, clickCount: 1,
          pressure: 1)!
      }
      area.resetSelection()
      logQA("Testing snap indicator on a new selection")
      let indicator = CGPoint(x: area.bounds.width - 100, y: area.bounds.height - 36)
      area.mouseDown(with: event(.leftMouseDown, indicator))
      area.mouseUp(with: event(.leftMouseUp, indicator))
      precondition(defaults.bool(forKey: "captureSnap"))
      area.mouseDown(with: event(.leftMouseDown, CGPoint(x: 26, y: 45)))
      area.mouseUp(with: event(.leftMouseUp, CGPoint(x: 660, y: 402)))
      logQA("Snapped drag: " + String(describing: area.box))
      precondition(area.box == sampleRect)
      defaults.set(false, forKey: "captureSnap")
      area.switchMode?(.area)
      precondition(controller.picker == nil && picker.frozenCrop != nil)
      let result = NSBitmapImageRep(data: controller.library.shots[0].data)!
      let scale = source.pixelsWide / Int(area.bounds.width)
      precondition(result.pixelsWide == 640 * scale && result.pixelsHigh == 360 * scale)
      let x0 = Int(sampleRect.minX) * scale
      let y0 = source.pixelsHigh - Int(sampleRect.maxY) * scale
      for x in [0, result.pixelsWide - 1] {
        for y in [0, scale, result.pixelsHigh - 1] {
          let expected = baseline.colorAt(x: x0 + x, y: y0 + y)!.usingColorSpace(.sRGB)!
          let actual = result.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)!
          precondition(expected.isEqual(actual))
        }
      }
      logQA("Delivered PNG dimensions and corners OK")
    }
    logQA("Record sheet OK")
  }
#endif
