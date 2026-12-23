#if DEBUG
  import AppKit
  import Capture
  import ImageEditing
  import MacAdapters
  import SwiftUI
  @testable import RecorteApp

  extension Editor {
    /// A background window can consume the first mouse down just to activate.
    /// Keep hit testing the real view hierarchy when exercising its responder directly.
    @MainActor
    func deliverTestGesture(_ event: NSEvent) {
      if event.type == .leftMouseDown {
        guard let root = contentView, let frame = root.superview else {
          checkUI(false, "The editor is detached from its window")
          return
        }
        let position = frame.convert(event.locationInWindow, from: nil)
        checkUI(root.hitTest(position) === canvas, "Expected the editor canvas under the pointer")
      }
      if NSApp.isActive && isKeyWindow {
        sendEvent(event)
        return
      }
      switch event.type {
      case .leftMouseDown: canvas.mouseDown(with: event)
      case .leftMouseDragged: canvas.mouseDragged(with: event)
      case .leftMouseUp: canvas.mouseUp(with: event)
      default: checkUI(false, "Unexpected editor gesture")
      }
    }
  }

  @MainActor
  func verifyEditor(_ w: Editor, controller: AppController, cg: CGImage, png: Data) {
    let root = w.contentView!
    let c = w.canvas
    precondition(w.toolbar?.items.count == 3)
    logQA("Toolbar visible: " + String(w.toolbar?.visibleItems?.count ?? -1))
    func snapshot(_ name: String) {
      w.display()
      let b = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
      root.cacheDisplay(in: root.bounds, to: b)
      try! b.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent(name + ".png"))
      logQA(name + " " + String(describing: root.bounds))
    }
    snapshot("initial")
    w.backgroundTool()
    w.state.backdrop = Backdrop(palette: 0, padding: 20, radius: 4, shadow: 55)
    documentWindow(w, "editor")
    let beforeGrid = c.png()
    let cycle = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: 0,
      windowNumber: w.windowNumber, context: nil, characters: "G", charactersIgnoringModifiers: "G",
      isARepeat: false, keyCode: 5)!
    for grid in CompositionGrid.allCases.dropFirst() {
      precondition(w.performKeyEquivalent(with: cycle) && c.grid == grid)
      documentWindow(w, "grid-" + String(describing: grid))
      precondition(c.png() == beforeGrid)
    }
    precondition(w.performKeyEquivalent(with: cycle) && c.grid == .off)
    logQA("Six composition overlays cycled without altering the editor PNG")
    w.state.backdrop = Backdrop(palette: 5, padding: 0, radius: 0, shadow: 0)
    w.backgroundTool()
    w.choose(.text)
    c.beginText(Mark(tool: .text, a: CGPoint(x: 20, y: 30), b: CGPoint(x: 20, y: 30)), index: nil)
    let field = c.subviews.compactMap { $0 as? NSTextField }.first!
    logQA("Field active: " + String(field.currentEditor() != nil))
    if let editor = field.currentEditor() {
      editor.string = "Inline"
    } else {
      field.stringValue = "Inline"
    }
    c.finishText()
    logQA("Result " + String(describing: c.marks.last?.text))
    precondition(c.marks.last?.text == "Inline")
    w.back()
    precondition(c.marks.isEmpty)
    logQA("Inline text OK")
    w.makeKeyAndOrderFront(nil)
    w.makeFirstResponder(c)
    logQA("Editor gesture routing: app active=\(NSApp.isActive), window key=\(w.isKeyWindow)")
    func drag(_ tool: AnnotationTool, _ x: Int, _ y: Int, _ u: Int, _ v: Int) {
      w.choose(tool)
      for (kind, a, b) in [
        (NSEvent.EventType.leftMouseDown, x, y), (.leftMouseDragged, u, v), (.leftMouseUp, u, v),
      ] {
        let r = c.area
        let p = c.convert(
          CGPoint(x: r.minX + CGFloat(a) * r.width / 720, y: r.minY + CGFloat(b) * r.height / 400),
          to: nil)
        // Draw over an existing pixelated region. Without Option, the gesture
        // intentionally selects and moves that mask instead of adding a new one.
        let flags: NSEvent.ModifierFlags = tool == .blackout ? .option : []
        let e = NSEvent.mouseEvent(
          with: kind, location: p, modifierFlags: flags, timestamp: 0, windowNumber: w.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        w.deliverTestGesture(e)
      }
      logQA("Tool \(tool) marks \(c.marks.map{$0.tool})")
    }
    drag(.arrow, 410, 340, 538, 292)
    drag(.rectangle, 700, 229, 560, 168)
    w.state.shapeFill.style = .solid
    drag(.rectangle, 282, 93, 482, 110)
    checkUI(c.marks.last?.fill.style == .solid)
    w.state.shapeFill.style = .outline
    drag(.ellipse, 37, 289, 117, 232)
    drag(.highlight, 150, 136, 270, 155)
    checkUI(
      c.marks.map { $0.tool } == [.arrow, .rectangle, .rectangle, .ellipse, .highlight])
    drag(.draw, 40, 50, 130, 90)
    drag(.line, 300, 50, 420, 50)
    drag(.counter, 240, 40, 240, 40)
    precondition(c.marks.count == 8)
    snapshot("annotated")
    try! c.png()!.write(to: dir.appendingPathComponent("export.png"))
    w.back()
    logQA("Undo \(c.marks.count)")
    w.forwardMark()
    precondition(c.marks.count == 8)
    logQA("Redo OK")
    w.pinResult()
    precondition(controller.previews.last!.pinned)
    controller.closeOverlay(controller.previews.last!)
    drag(.pixelate, 90, 100, 210, 170)
    drag(.blur, 280, 260, 400, 310)
    drag(.spotlight, 60, 90, 580, 340)
    logQA("Effects: " + String(c.marks.filter { $0.effect != nil }.count))
    snapshot("effects")
    drag(.blackout, 100, 100, 200, 150)
    checkUI(c.marks.last?.tool == .blackout, "Expected an independent opaque mask")
    let before = c.marks.last!.a
    drag(.select, 150, 125, 240, 175)
    precondition(c.marks.last!.a != before)
    w.back()
    precondition(c.marks.last!.a == before)
    w.forwardMark()
    precondition(c.marks.last!.a != before)
    logQA("Move + undo + redo OK")
    controller.receive(png, action: .pin)
    let pin = controller.previews.last!
    precondition(pin.pinned && pin.isVisible)
    let originalWidth = pin.frame.width
    pin.resizeImage(1.2)
    precondition(pin.frame.width > originalWidth)
    controller.perform(.togglePins)
    precondition(!pin.isVisible)
    controller.perform(.togglePins)
    precondition(pin.isVisible)
    controller.closeOverlay(pin)
    logQA("Pin + zoom + hide + restore OK")
    w.backgroundTool()
    precondition(!w.sidebar.isHidden)
    w.state.backdrop = Backdrop(palette: 1, padding: 10, radius: 4, shadow: 40)
    snapshot("background")
    let framed = NSBitmapImageRep(data: c.png()!)!
    precondition(framed.pixelsWide > cg.width)
    w.backgroundTool()
    precondition(
      w.sidebar.isHidden && NSBitmapImageRep(data: c.png()!)!.pixelsWide == framed.pixelsWide)
    w.zoomTo(2)
    precondition(c.zoom == 2)
    w.zoomTo(nil)
    logQA("Background UI OK")
    w.setContentSize(NSSize(width: 940, height: 320))
    snapshot("small")
    logQA("Screen permission for QA: \(CGPreflightScreenCaptureAccess())")
    w.close()
    logQA("Closed \(controller.windows.openWindows.compactMap { $0 as? Editor }.isEmpty)")
  }
#endif
