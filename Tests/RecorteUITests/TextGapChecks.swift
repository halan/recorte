#if DEBUG
  import AppKit
  import Capture
  @testable import RecorteApp

  /// Derive both expected edges from the ink in the whole row, independently
  /// of the ruler. Font metrics and antialiasing can vary across macOS versions.
  @MainActor
  func verifyTextGaps() {
    let defaults = UserDefaults.standard
    let key = RegionView.letterBoundsKey
    let previous = defaults.object(forKey: key)
    defaults.removeObject(forKey: key)
    defer { defaults.set(previous, forKey: key) }
    let frame = CGRect(x: 0, y: 0, width: 600, height: 112)
    let window = RegionWindow(
      contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let view = RegionView(frame: frame)
    window.contentView = view
    view.freeze = true
    view.ruler = true
    func click(_ point: CGPoint) {
      for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(
          with: kind, location: point, modifierFlags: [], timestamp: 0,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
          pressure: 1)!
        if kind == .leftMouseDown {
          view.mouseDown(with: event)
        } else {
          view.mouseUp(with: event)
        }
      }
    }
    func toggleLetterBounds(from enabled: Bool) {
      let menu = view.rulerMenu()
      let index = menu.indexOfItem(withTag: RegionView.RulerCommand.letterBounds.rawValue)
      checkUI(index >= 0 && menu.items[index].state == (enabled ? .on : .off))
      menu.performActionForItem(at: index)
      checkUI(view.useLetterBounds != enabled)
      checkUI(RegionView(frame: frame).useLetterBounds != enabled)
    }
    for scale in [1, 2] {
      let width = 600 * scale
      let height = 112 * scale
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 32)!
      NSGraphicsContext.saveGraphicsState()
      let ctx = NSGraphicsContext(bitmapImageRep: rep)!
      NSGraphicsContext.current = ctx
      let density = CGFloat(scale)
      ctx.cgContext.scaleBy(x: density, y: density)
      NSColor.white.setFill()
      frame.fill()
      NSColor(white: 0.86, alpha: 1).setFill()
      CGRect(x: 0, y: 46, width: 600, height: 20).fill()
      for i in -2...2 {
        let labels = [
          (i == 0 ? "Recorte" : "Project resources", 20),
          (i == 0 ? "Yesterday" : "Today", i == 0 ? 493 : 458),
        ]
        for (text, x) in labels {
          (text as NSString).draw(
            at: CGPoint(x: x, y: 48 + i * 20),
            withAttributes: [
              .font: NSFont.systemFont(ofSize: 13),
              .foregroundColor: NSColor(white: x == 20 ? 0.15 : 0.4, alpha: 1),
            ])
        }
      }
      NSGraphicsContext.restoreGraphicsState()
      let ref = rep.bitmapData![(height - 1 - 56 * scale) * rep.bytesPerRow + 300 * scale * 4]
      var lower = 0
      var upper = width
      for y in (46 * scale)..<(66 * scale) {
        let row = rep.bitmapData! + (height - 1 - y) * rep.bytesPerRow
        for x in 0..<width where abs(Int(row[4 * x]) - Int(ref)) > RulerTolerance.medium.rawValue {
          if x < 300 * scale { lower = max(lower, x + 1) } else { upper = min(upper, x) }
        }
      }
      let box = CGRect(
        x: CGFloat(lower) / density, y: 46, width: CGFloat(upper - lower) / density, height: 20)
      view.snapshot = rep.cgImage!
      for y in (46 * scale + 1)..<(66 * scale) {
        view.board = RulerBoard()
        view.resetSelection()
        let point = CGPoint(x: 270, y: CGFloat(y) / density)
        view.hover(at: point)
        checkUI(
          view.measurement?.horizontal == PixelGap(lower, upper),
          "Text gap at \(scale)x, row \(y): \(String(describing:view.measurement)) expected \(lower)..<\(upper)"
        )
        click(point)
        checkUI(
          view.board.marks == [.object(box)],
          "Pinned text gap at \(scale)x, row \(y): \(view.board.marks) expected \(box)")
      }
      let result = view.frozenOutput(in: frame)!
      let output = NSBitmapImageRep(cgImage: result)
      for y in (46 * scale)..<(66 * scale) {
        for x in [lower - 1, upper] {
          let color = output.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
          checkUI(
            abs(color.redComponent - color.greenComponent) < 0.02,
            "Ruler stroke crossed the text boundary at (\(x), \(y))")
        }
      }
      try! output.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent("text-gap-\(scale)x.png"))
      // Compare the outer bounds with the first contrast through the Y stem.
      let point = CGPoint(x: 270, y: 54)
      view.snapToAreas = false
      view.hover(at: point)
      checkUI(view.measurement?.horizontal == PixelGap(lower, upper))
      toggleLetterBounds(from: true)
      checkUI(view.board.marks == [.object(box)])
      let row = rep.bitmapData! + (height - 1 - 54 * scale) * rep.bytesPerRow
      func contrast(at x: Int) -> Bool {
        abs(Int(row[x * 4]) - Int(row[(x - 1) * 4])) > RulerTolerance.medium.rawValue
      }
      let left = (1...270 * scale).last(where: contrast)!
      let right = (270 * scale..<width).first(where: contrast)!
      checkUI(
        right > upper && view.measurement?.horizontal == PixelGap(left, right),
        "Contour at \(scale)x: \(String(describing: view.measurement)) expected \(left)..<\(right), outer edge \(upper)"
      )
      view.board.clear()
      click(point)
      let raw = CGRect(
        x: CGFloat(left) / density, y: 46, width: CGFloat(right - left) / density, height: 20)
      checkUI(view.board.marks == [.object(raw)], "Contour pin differs from hover")
      let contour = NSBitmapImageRep(cgImage: view.frozenOutput(in: frame)!)
      try! contour.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent("text-contour-\(scale)x.png"))
      toggleLetterBounds(from: false)
      checkUI(
        view.board.marks == [.object(raw)] && view.measurement?.horizontal == PixelGap(lower, upper)
      )
      view.snapToAreas = true
      logQA("Contour \(scale)x: \(left)..<\(right) px, menu state and pinned marks verified")
      logQA(
        "Text gap \(scale)x: \(lower)..<\(upper) px, hover and pinned rectangle agree across \(20*scale-1) scanlines"
      )
    }
  }
#endif
