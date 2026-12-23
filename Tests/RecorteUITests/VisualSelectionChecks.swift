#if DEBUG
  import AppKit
  import Capture
  import SwiftUI
  @testable import RecorteApp

  @MainActor
  func verifyEditorOpening(_ controller: AppController) async {
    let full = dashboard(scale: 2, secondGap: 24)
    let small = full.cropping(to: CGRect(x: 60, y: 232, width: 1040, height: 532))!
    let prefs = UserDefaults.standard
    let prior = prefs.volatileDomain(forName: UserDefaults.argumentDomain)
    var options = prior
    options["editorPadding"] = 0
    options["history"] = true
    options["preview"] = true
    options["autoCopy"] = false
    options["autoSave"] = false
    options["alsoEdit"] = false
    options["scanPreview"] = false
    prefs.setVolatileDomain(options, forName: UserDefaults.argumentDomain)
    defer { prefs.setVolatileDomain(prior, forName: UserDefaults.argumentDomain) }
    for (pixels, name) in [(small, "editor-original-size"), (full, "editor-fit")] {
      controller.receive(pixels.pngData()!, scale: 2)
      let preview = controller.previews.last!
      let logical = pixels.pointSize(at: 2)
      checkUI(
        preview.shot.size == logical && controller.library.shots.first?.image?.size == logical)
      let start = preview.frame
      let view = preview.contentView as! NSHostingView<Quick>
      // Activation can change the usable desktop between openings.
      let screen =
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!
      let cap = EditorSizing.limit(on: screen.visibleFrame)
      if pixels === small {
        preview.display()
        let center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        let handle = view.hitTest(center) as! ScreenshotDrag.Handle
        func click(_ count: Int) {
          func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(
              with: type, location: center, modifierFlags: [], timestamp: 0,
              windowNumber: preview.windowNumber, context: nil, eventNumber: 0,
              clickCount: count, pressure: 1)!
          }
          handle.mouseDown(with: event(.leftMouseDown))
          handle.mouseUp(with: event(.leftMouseUp))
        }
        let count = controller.windows.openWindows.count
        click(1)
        checkUI(preview.isVisible && controller.windows.openWindows.count == count)
        click(2)
      } else {
        view.rootView.perform(.annotate)
      }
      let editor = controller.windows.openWindows.last as! Editor
      checkUI(!preview.isVisible)
      if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        checkUI(editor.openingFlight == nil)
      } else if let flight = editor.openingFlight {
        checkUI(flight.transition.source == start && flight.transition.expanding)
        checkUI(flight.window.ignoresMouseEvents && editor.canvas.alphaValue == 0)
        await expectEventually("The preview expands into the editor") {
          editor.openingFlight == nil
        }
        let landing = editor.convertToScreen(editor.canvas.convert(editor.canvas.area, to: nil))
        checkUI(
          flight.transition.destination == landing && !flight.window.isVisible,
          "Expected \(landing), got \(flight.transition.destination)")
      } else {
        checkUI(false, "Missing editor transition")
      }
      checkUI(editor.alphaValue == 1 && editor.canvas.alphaValue == 1)
      documentWindow(editor, name)
      let c = editor.canvas
      checkUI(c.source.size == logical && c.imageScale == 2)
      checkUI(
        editor.frame.width <= cap.width && editor.frame.height <= cap.height,
        "Frame \(editor.frame) exceeds \(cap)")
      let space = editor.viewport.contentSize
      if logical.width <= space.width && logical.height <= space.height {
        checkUI(c.zoom == 1 && c.area.size == logical)
      } else {
        checkUI(c.zoom < 1 && c.area.width <= space.width && c.area.height <= space.height)
      }
      let output = c.renderedImage()!
      checkUI(output.width == pixels.width && output.height == pixels.height)
      logQA(
        "\(name) source \(logical) pt, zoom \(editor.state.zoom)%, window \(editor.frame.size), limit \(cap), exported \(output.width) x \(output.height) px"
      )
      editor.close()
    }
    let panel = controller.makePreview(
      NSImage(cgImage: small, size: small.pointSize(at: 2)), scale: 2)!
    controller.editPreview(panel, pixels: small)
    let editor = controller.windows.openWindows.last as! Editor
    let flight = editor.openingFlight
    editor.close()
    checkUI(editor.openingFlight == nil && flight?.window.isVisible != true)
  }

  @MainActor
  func dashboard(scale: CGFloat, secondGap: Int) -> CGImage {
    let size = CGSize(width: 840, height: 480)
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
      pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = graphics
    graphics.cgContext.scaleBy(x: scale, y: scale)
    NSColor(srgbRed: 0.90, green: 0.92, blue: 0.96, alpha: 1).setFill()
    CGRect(origin: .zero, size: size).fill()
    func text(_ value: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor) {
      (value as NSString).draw(
        at: CGPoint(x: x, y: y),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: color,
        ])
    }
    text("Activity", x: 42, y: 375, size: 26, color: .black)
    text("This week", x: 696, y: 378, size: 15, color: .darkGray)
    let cards: [(CGFloat, String, String, NSColor)] = [
      (294 - 24 / scale - 236, "Changes", "246", .systemCyan),
      (294, "Builds", "128", .systemMint),
      (530 + CGFloat(secondGap) / scale, "Reviews", "72", .systemOrange),
    ]
    for (index, card) in cards.enumerated() {
      let (x, label, value, tint) = card
      let rect = CGRect(x: x, y: 132, width: 236, height: 192)
      NSColor(srgbRed: 0.095, green: 0.145, blue: 0.23, alpha: 1).setFill()
      NSBezierPath(roundedRect: rect, xRadius: 16, yRadius: 16).fill()
      text(label, x: x + 22, y: 281, size: 15, color: .white)
      text(value, x: x + 22, y: 232, size: 32, color: .white)
      tint.setFill()
      for n in 0..<14 {
        let bar = CGRect(
          x: x + 22 + CGFloat(n) * 14, y: 155, width: 9,
          height: CGFloat(12 + (n * 31 + index * 14) % 51))
        NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3).fill()
      }
    }
    return rep.cgImage!
  }

  @MainActor
  private func iconGrid(scale: CGFloat) -> CGImage {
    let ctx = CGContext(
      data: nil, width: Int(840 * scale), height: Int(480 * scale), bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    ctx.scaleBy(x: scale, y: scale)
    NSColor.white.setFill()
    CGRect(x: 0, y: 0, width: 840, height: 480).fill()
    let names = [
      "Build", "Files", "Assets", "Scripts", "Docs", "Source", "Media", "Tests",
      "Release notes", "Editor", "Images", "Packages", "Views", "Debug", "App",
    ]
    for (index, name) in names.enumerated() {
      let x = CGFloat(80 + (index % 8) * 96)
      let y: CGFloat = index < 8 ? 338 : 180
      func tile(_ rect: CGRect, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
      }
      if index == 9 {
        tile(CGRect(x: x - 36, y: y - 8, width: 72, height: 80), .init(white: 0.9, alpha: 1))
      }
      let width: CGFloat = index == 7 ? 76 : 56
      let icon = CGRect(x: x - width / 2, y: y, width: width, height: 64)
      if index == 7 {
        tile(icon, .init(white: 0.92, alpha: 1))
        tile(icon.insetBy(dx: 4, dy: 4), .white)
        NSColor.darkGray.setFill()
        for line in 0..<5 {
          CGRect(x: x - 22, y: y + 43 - CGFloat(line) * 5, width: 40, height: 2).fill()
        }
      } else {
        tile(icon, .systemBlue)
      }
      let label = name as NSString
      let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black,
      ]
      if index == 9 {
        tile(CGRect(x: x - 29, y: y - 38, width: 58, height: 28), .init(white: 0.86, alpha: 1))
      }
      label.draw(
        at: CGPoint(x: x - label.size(withAttributes: attrs).width / 2, y: y - 29),
        withAttributes: attrs)
    }
    return ctx.makeImage()!
  }

  @MainActor
  func verifyVisualSelection() {
    let defaults = UserDefaults.standard
    let domain = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    var prefs = domain
    for key in ["rulerSnap", "captureSnap"] { prefs[key] = true }
    prefs["magnifier"] = false
    defaults.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
    defer { defaults.setVolatileDomain(domain, forName: UserDefaults.argumentDomain) }
    verifyTextGaps()
    let frame = CGRect(x: 0, y: 0, width: 840, height: 480)
    let window = RegionWindow(
      contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let view = RegionView(frame: frame)
    window.contentView = view
    view.freeze = true
    func stage(_ name: String) {
      view.layoutSubtreeIfNeeded()
      let rep = view.bitmapImageRepForCachingDisplay(in: frame)!
      view.cacheDisplay(in: frame, to: rep)
      try! rep.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent(name + ".png"))
    }
    func mouse(_ type: NSEvent.EventType, _ point: CGPoint, _ flags: NSEvent.ModifierFlags = [])
      -> NSEvent
    {
      NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: flags, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func holdOption(_ state: Bool) {
      view.flagsChanged(
        with: NSEvent.keyEvent(
          with: .flagsChanged, location: .zero,
          modifierFlags: state ? .option : [], timestamp: 0, windowNumber: window.windowNumber,
          context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
          keyCode: 58)!)
    }
    for scale: CGFloat in [1, 2] {
      let from = CGPoint(x: 294 - 14 / scale, y: 123)
      let to = CGPoint(x: 530 + 20 / scale, y: 332)
      let target = CGRect(x: 294, y: 132, width: 236, height: 192)
      view.resetSelection()
      view.board = RulerBoard()
      view.ruler = true
      view.snapshot = dashboard(scale: scale, secondGap: 40)
      view.mouseMoved(with: mouse(.mouseMoved, CGPoint(x: from.x, y: 211)))
      precondition(view.box.isEmpty && view.measurement?.horizontal?.length == 24)
      if scale == 2 { stage("gap") }
      holdOption(true)
      precondition(view.measurement == nil && view.snapping)
      holdOption(false)
      precondition(view.measurement?.horizontal?.length == 24)
      let a = CGPoint(x: 284, y: 126)
      let b = CGPoint(x: 537, y: 331)
      view.mouseDown(with: mouse(.leftMouseDown, a))
      view.mouseDragged(with: mouse(.leftMouseDragged, b))
      precondition(view.proposal?.box == target, "Expected \(target) at \(scale)x, got \(view.box)")
      if scale == 2 { stage("fit") }
      view.mouseUp(with: mouse(.leftMouseUp, b))
      precondition(view.box == target && view.proposal == nil)
      func key(_ text: String, _ flags: NSEvent.ModifierFlags = [], code: UInt16 = 0) {
        view.keyDown(
          with: NSEvent.keyEvent(
            with: .keyDown, location: .zero,
            modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!)
      }
      view.mouseMoved(with: mouse(.mouseMoved, CGPoint(x: from.x, y: 180)))
      key("h")
      precondition(view.board.marks.count == 2)
      for point in [CGPoint(x: 400, y: 129), CGPoint(x: 400, y: 328)] {
        view.mouseMoved(with: mouse(.mouseMoved, point))
        key("h", .shift)
      }
      precondition(view.board.guides(horizontal: true, in: 0...480) == [132, 324])
      for x: CGFloat in [294, 530] {
        view.mouseMoved(with: mouse(.mouseMoved, CGPoint(x: x, y: 221)))
        key("v", .shift)
      }
      let guideStart = CGPoint(x: 294, y: 230)
      let guideStop = CGPoint(x: 270, y: 230)
      view.mouseDown(with: mouse(.leftMouseDown, guideStart))
      view.mouseDragged(with: mouse(.leftMouseDragged, guideStop, .option))
      view.mouseUp(with: mouse(.leftMouseUp, guideStop, .option))
      precondition(view.board.guides(horizontal: false, in: 0...840) == [270, 530])
      key("z", .command)
      precondition(view.board.guides(horizontal: false, in: 0...840) == [294, 530])
      key("+")
      precondition(view.tolerance == .high)
      key("-")
      precondition(view.tolerance == .medium)
      let marksBeforeTolerance = view.board.marks
      for expected in [RulerTolerance.high, .zero, .low, .medium] {
        key("t")
        precondition(view.tolerance == expected && view.board.marks == marksBeforeTolerance)
      }
      view.mouseMoved(with: mouse(.mouseMoved, CGPoint(x: 20, y: 200), .shift))
      precondition(view.showingCrosshair)
      view.mouseMoved(with: mouse(.mouseMoved, CGPoint(x: 20, y: 200)))
      precondition(!view.showingCrosshair)
      let second = CGRect(x: 294 - 24 / scale - 236, y: 132, width: 236, height: 192)
      view.rightMouseDown(with: mouse(.rightMouseDown, second.origin))
      let end = CGPoint(x: second.maxX, y: second.maxY)
      view.rightMouseDragged(with: mouse(.rightMouseDragged, end))
      view.rightMouseUp(with: mouse(.rightMouseUp, end))
      precondition(view.board.marks.last == .object(second))
      if scale == 2 { stage("ruler-multiple") }
      // This view is reused across display scales. Start each case denied.
      view.confirmRulerAccess = { false }
      var clean = [RulerCrop]()
      view.captureObjects = { clean = $0 }
      view.mouseMoved(with: mouse(.mouseMoved, CGPoint(x: 380, y: 250)))
      key("", code: 36)
      precondition(clean.isEmpty, "Do not deliver a frozen image after losing permission")
      view.confirmRulerAccess = { true }
      if scale == 2 { stage("ruler-object") }
      key("", code: 36)
      precondition(clean.map(\.rect) == [target])
      key("", .shift, code: 36)
      precondition(clean.map(\.rect) == [target, second])
      precondition(
        clean.first?.png
          == frozenSelection(view.snapshot!, box: target, display: frame.size)?.pngData(scale: scale))
      view.captureObjects = nil
      let before = view.board.marks
      let frozenDashboard = view.snapshot
      view.setBackgroundMode(true)
      precondition(window.ignoresMouseEvents && !window.canBecomeKey && view.snapshot == nil)
      if scale == 2 { stage("ruler-background") }
      view.setBackgroundMode(false)
      precondition(!window.ignoresMouseEvents && window.canBecomeKey && view.board.marks == before)
      view.snapshot = frozenDashboard
      key("g", .shift)
      precondition(view.grid == .thirds && view.snapping)
      key("g", .shift)
      precondition(view.grid == .golden && view.snapping)
      if scale == 2 { stage("ruler-golden") }
      key("z", .command)
      precondition(view.board.marks.count == 6)
      key("s", .command)
      precondition(view.cropping)
      key("", code: 53)
      precondition(!view.cropping && view.board.marks.count == 6)
      key("s", .command)
      var crop: CGRect?
      view.finish = { crop = $0 }
      let origin = CGPoint(x: 15, y: 71)
      let stop = CGPoint(x: 820, y: 442)
      view.mouseDown(with: mouse(.leftMouseDown, origin, .option))
      view.mouseDragged(with: mouse(.leftMouseDragged, stop, .option))
      if scale == 2 { stage("ruler-golden-crop") }
      if scale == 2 {
        view.grid = .off
        stage("ruler-capture")
        view.grid = .golden
      }
      view.mouseUp(with: mouse(.leftMouseUp, stop, .option))
      precondition(crop == CGRect(x: 15, y: 71, width: 805, height: 371))
      precondition(view.grid == .golden)
      let output = view.frozenOutput(in: crop!)!
      view.grid = .off
      precondition(output.pngData() == view.frozenOutput(in: crop!)!.pngData())
      precondition(output.width == 805 * Int(scale) && output.height == 371 * Int(scale))
      let measured = NSBitmapImageRep(cgImage: output)
      let pixel = measured.colorAt(x: Int(279 * scale), y: Int(45 * scale))!.usingColorSpace(.sRGB)!
      precondition(pixel.blueComponent > pixel.redComponent + 0.2)
      try! measured.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent("ruler-\(Int(scale))x.png"))
      view.cancelRulerGesture()
      view.board = RulerBoard()
      let round = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(840 * scale),
        pixelsHigh: Int(480 * scale), bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
      let context = NSGraphicsContext(bitmapImageRep: round)!.cgContext
      context.scaleBy(x: scale, y: scale)
      context.setFillColor(gray: 1, alpha: 1)
      context.fill(frame)
      context.setFillColor(gray: 0, alpha: 1)
      let circle = CGRect(x: 360, y: 180, width: 120, height: 120)
      context.fillEllipse(in: circle)
      view.snapshot = round.cgImage
      let loopStart = CGPoint(x: 540, y: 240)
      view.mouseDown(with: mouse(.leftMouseDown, loopStart))
      for step in 1...32 {
        let angle = CGFloat(step) * .pi / 16
        view.mouseDragged(
          with: mouse(
            .leftMouseDragged,
            CGPoint(x: 420 + 120 * cos(angle), y: 240 + 100 * sin(angle))))
      }
      precondition(view.proposal?.box == circle)
      view.mouseUp(with: mouse(.leftMouseUp, loopStart))
      precondition(view.board.objects == [circle])
      view.board.clear()
      view.snapshot = frozenDashboard
      view.ruler = false
      view.mouseDown(with: mouse(.leftMouseDown, from))
      view.mouseDragged(with: mouse(.leftMouseDragged, to))
      let result = target.insetBy(dx: -12 / scale, dy: 0)
      precondition(view.proposal?.x.mirrored == true && view.box == result)
      if scale == 2 { stage("margin") }
      holdOption(true)
      precondition(view.proposal == nil && view.box.minX == from.x && view.box.maxX == to.x)
      holdOption(false)
      precondition(view.proposal?.box == result)
      var delivered: CGRect?
      view.finish = { delivered = $0 }
      view.mouseUp(with: mouse(.leftMouseUp, to))
      precondition(delivered == result)
      let png = frozenSelection(view.snapshot!, box: result, display: frame.size)!
      precondition(png.width == Int(236 * scale) + 24 && png.height == Int(192 * scale))
      if scale == 2 {
        try! png.pngData()!.write(to: dir.appendingPathComponent("margin-output.png"))
      }
      view.resetSelection()
      view.snapshot = dashboard(scale: scale, secondGap: 8)
      let short = CGPoint(x: 530 + 6 / scale, y: 331)
      view.mouseDown(with: mouse(.leftMouseDown, from))
      view.mouseDragged(with: mouse(.leftMouseDragged, short))
      precondition(view.proposal?.x.insufficientSpace == 8 && view.box.maxX == short.x)
      if scale == 2 { stage("short-gap") }
      view.mouseUp(with: mouse(.leftMouseUp, short, .option))
      precondition(delivered?.minX == from.x && delivered?.maxX == short.x)
      view.resetSelection()
      view.snapshot = iconGrid(scale: scale)
      let corner = CGPoint(x: 24, y: 420)
      let opposite = CGPoint(x: 824, y: 38)
      view.mouseDown(with: mouse(.leftMouseDown, corner))
      view.mouseDragged(with: mouse(.leftMouseDragged, opposite))
      let balanced = view.box
      precondition(balanced.minX == corner.x && balanced.minY == 124 && balanced.height == 296)
      precondition(balanced.maxX > 790 && balanced.maxX < 818)
      let content = view.proposal!.group!.content
      holdOption(true)
      precondition(view.box.maxX == opposite.x && view.box.minY == opposite.y)
      holdOption(false)
      view.mouseUp(with: mouse(.leftMouseUp, opposite))
      precondition(delivered == balanced)
      let group = frozenSelection(view.snapshot!, box: delivered!, display: frame.size)!
      let pixels = NSBitmapImageRep(cgImage: group)
      let left = (0..<Int(34 * scale)).first { col in
        (Int(227 * scale)..<Int(278 * scale)).contains { row in
          pixels.colorAt(x: col, y: row)!.brightnessComponent < 0.95
        }
      }!
      let right = group.width - Int((790 - corner.x) * scale)
      precondition(abs(left - right) <= 1 && group.height == Int(296 * scale))
      logQA("Sparse grid name and icon padding at \(scale)x: \(left) / \(right) px")
      if scale == 2 {
        try! group.pngData()!.write(to: dir.appendingPathComponent("group-output.png"))
      }

      view.resetSelection()
      let start = CGPoint(x: content.minX - 25 / scale, y: content.maxY + 39 / scale)
      let groupStop = CGPoint(x: content.maxX - 1 / scale, y: content.minY - 35 / scale)
      view.mouseDown(with: mouse(.leftMouseDown, start))
      view.mouseDragged(with: mouse(.leftMouseDragged, groupStop))
      let mirrored = view.box
      precondition(view.proposal?.group?.suggestedMargin == 24)
      if scale == 2 { stage("group-margin") }
      key("e")
      let uniform = content.insetBy(dx: -24 / scale, dy: -24 / scale)
      precondition(view.box == uniform)
      if scale == 2 { stage("group-uniform") }
      key("e")
      precondition(view.box == mirrored)
      key("e")
      holdOption(true)
      precondition(view.proposal == nil && view.box.maxX == groupStop.x)
      holdOption(false)
      precondition(view.box == uniform)
      view.mouseUp(with: mouse(.leftMouseUp, groupStop))
      precondition(delivered == uniform)
      if scale == 2 {
        try! view.frozenOutput(in: uniform)!.pngData()!.write(
          to: dir.appendingPathComponent("group-uniform-output.png"))
      }
      view.resetSelection()
      view.mouseDown(with: mouse(.leftMouseDown, start))
      view.mouseDragged(with: mouse(.leftMouseDragged, groupStop))
      precondition(view.box == mirrored)
      view.mouseUp(with: mouse(.leftMouseUp, groupStop))
      view.resetSelection()
      let image = view.snapshot
      view.snapshot = nil
      view.mouseDown(with: mouse(.leftMouseDown, start))
      view.mouseDragged(with: mouse(.leftMouseDragged, groupStop))
      precondition(view.proposal == nil)
      view.snapshot = image
      precondition(view.box == mirrored)
      view.mouseUp(with: mouse(.leftMouseUp, groupStop))
      logQA("Group shadow, 24 px equal margins, E toggle, Option and gesture reset at \(scale)x OK")
    }
    logQA(
      "Held distances, multiple objects, guide snap and move, tolerance, undo, cancel and measured PNG crops at 1x and 2x OK"
    )
    logQA(
      "Hover, four edges, 12 px mirror, 8 px refusal, Option and PNG boundaries at 1x and 2x OK")
  }
#endif
