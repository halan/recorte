#if DEBUG
  import AppKit
  import ImageEditing
  import SwiftUI
  @testable import RecorteApp

  @MainActor
  func verifyArrowEditing(_ controller: AppController) async {
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 480, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor(srgbRed: 0.09, green: 0.14, blue: 0.24, alpha: 1).setFill()
    CGRect(x: 0, y: 0, width: 800, height: 480).fill()
    for (i, title) in ["Uniform", "Tapered", "Open head", "Double Arrow"].enumerated() {
      let y = CGFloat(400 - 105 * i)
      (L(title) as NSString).draw(
        at: CGPoint(x: 36, y: y - 12),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: 20, weight: .medium), .foregroundColor: NSColor.white,
        ])
      NSColor.systemTeal.setFill()
      NSBezierPath(ovalIn: CGRect(x: 718, y: y - 18, width: 36, height: 36)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let editor = Editor(NSImage(cgImage: bitmap.cgImage!, size: .zero), router: controller)
    // At 75% the fixture needs a 600 × 360 viewport, even on a small CI display.
    editor.setContentSize(NSSize(width: 960, height: 480))
    editor.makeKeyAndOrderFront(nil)
    editor.contentView?.layoutSubtreeIfNeeded()
    defer { editor.close() }
    let c = editor.canvas
    editor.zoomTo(0.75)
    checkUI(c.visibleRect.contains(c.area), "Arrow handles must be visible before dragging")
    editor.state.color = Color(.sRGB, red: 1, green: 0.89, blue: 0.06)
    func drag(_ a: CGPoint, _ b: CGPoint, flags: NSEvent.ModifierFlags = []) {
      for (event, p) in [
        (NSEvent.EventType.leftMouseDown, a), (.leftMouseDragged, b), (.leftMouseUp, b),
      ] {
        let point = c.convert(
          CGPoint(x: c.area.minX + p.x * c.zoom, y: c.area.minY + p.y * c.zoom), to: nil)
        editor.deliverTestGesture(
          NSEvent.mouseEvent(
            with: event, location: point, modifierFlags: flags, timestamp: 0,
            windowNumber: editor.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
            pressure: 1)!)
      }
    }
    let prefs = UserDefaults.standard
    let keys = ["objectSnap", "doubleEndedArrow", "arrowStyle"]
    let saved = keys.map { ($0, prefs.object(forKey: $0)) }
    defer { for (key, value) in saved { prefs.set(value, forKey: key) } }
    prefs.set("doubleArrow", forKey: "arrowStyle")
    Editor.migrateEditorDefaults(prefs)
    checkUI(prefs.string(forKey: "arrowStyle") == "openArrow" && prefs.bool(forKey: "doubleEndedArrow"))
    prefs.set(AnnotationStyle.standard.rawValue, forKey: "arrowStyle")
    prefs.set(false, forKey: "objectSnap")
    let options = AnnotationTool.arrow.options
    for (i, option) in (options + [options[1]]).enumerated() {
      prefs.set(i == 3, forKey: "doubleEndedArrow")
      c.arrowStyle = option.style
      editor.choose(.arrow)
      let y = CGFloat(400 - 105 * i)
      drag(CGPoint(x: 250, y: y), CGPoint(x: 690, y: y))
      precondition(c.marks.last?.style == option.style)
    }
    precondition(c.marks.count == 4)
    drag(CGPoint(x: 340, y: 400), CGPoint(x: 340, y: 400))
    checkUI(c.selected == 0 && c.marks.count == 4 && editor.state.arrowStyle == .standard)
    drag(CGPoint(x: 350, y: 295), CGPoint(x: 350, y: 295))
    checkUI(c.selected == 1 && c.marks.count == 4 && editor.state.arrowStyle == .solidArrow)
    editor.choose(.select)
    for (index, y, delta) in [(2, 190, 47), (3, 85, -43)] {
      let middle = CGPoint(x: 470, y: y)
      drag(middle, middle)
      precondition(c.arrowIndex == index && editor.state.inspectingArrow)
      drag(middle, CGPoint(x: 420, y: y + delta))
      precondition(c.marks[index].bend == CGPoint(x: -50, y: delta))
    }
    await snapshotEditor(editor, "arrow-handles")
    let output = c.png()!
    try! output.write(to: dir.appendingPathComponent("arrow-styles.png"))
    c.clearSelection()
    precondition(c.png() == output)
    drag(CGPoint(x: 420, y: 42), CGPoint(x: 420, y: 42))
    precondition(c.arrowIndex == 3)
    drag(CGPoint(x: 690, y: 85), CGPoint(x: 650, y: 105))
    precondition(c.marks[3].arrow(c.baseStroke).point(.bend) == CGPoint(x: 400, y: 52))
    editor.state.thickness = 2
    editor.state.color = .green
    precondition(c.marks[3].weight == 2 && c.marks[2].weight == 1)
    editor.applyStyle(AnnotationTool.arrow.options[0])
    precondition(c.marks[3].style == .standard && c.marks.count == 4)
    editor.back()
    precondition(c.marks[3].style == .solidArrow && c.marks[3].doubleEnded)
    editor.forwardMark()
    precondition(c.marks[3].style == .standard)
    for _ in 0..<4 { editor.back() }
    precondition(c.png() == output)
    editor.state.selectObject(0)
    precondition(c.selected == 0 && editor.state.inspectingArrow)
    editor.state.comparing = true
    editor.state.removeSelection()
    precondition(c.png() == output && c.marks.count == 4)
    editor.state.comparing = false
    editor.state.removeSelection()
    precondition(c.marks.count == 3)
    editor.back()
    precondition(c.png() == output)
    editor.state.objects = true
    editor.state.selectObject(3)
    checkUI(editor.state.objects && editor.state.inspected?.doubleEnded == true)
    editor.state.selectObject(1)
    checkUI(!c.marks[1].doubleEnded && editor.state.arrowStyle == .solidArrow)
    editor.state.selectObject(3)
    checkUI(editor.state.inspected?.doubleEnded == true && c.png() == output)
    prefs.set(true, forKey: "objectSnap")
    prefs.set(false, forKey: "doubleEndedArrow")
    editor.choose(.rectangle)
    let a = CGPoint(x: 4, y: 111), b = CGPoint(x: 253, y: 192)
    drag(a, b)
    checkUI(
      c.marks.last?.a.x == 0 && c.marks.last?.b == CGPoint(x: 250, y: 190),
      "Snapped rectangle \(c.marks.last!.extent)")
    editor.back()
    drag(a, b, flags: .option)
    checkUI(c.marks.last?.a == a && c.marks.last?.b == b)
    editor.back()
    let toggle = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [],
      timestamp: 0, windowNumber: editor.windowNumber, context: nil, characters: "g",
      charactersIgnoringModifiers: "g", isARepeat: false, keyCode: 5)!
    checkUI(editor.performKeyEquivalent(with: toggle) && !c.objectSnapEnabled)
    drag(a, b)
    checkUI(c.marks.last?.a == a && c.marks.last?.b == b)
    editor.back()
    checkUI(editor.performKeyEquivalent(with: toggle) && c.objectSnapEnabled)
    drag(a, b, flags: .shift)
    checkUI(c.marks.last?.extent.width == c.marks.last?.extent.height)
    editor.back()
    checkUI(c.png() == output)
    logQA("Object snap to image edge and arrow endpoint, Option, G, Shift and undo OK")
    editor.state.shapeFill.style = .outline
    for (key, shape, filled) in [
      ("o", AnnotationTool.ellipse, false), ("f", .rectangle, true),
      ("o", .ellipse, true), ("r", .rectangle, true),
    ] {
      let shortcut = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: 0, windowNumber: editor.windowNumber, context: nil, characters: key,
        charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!
      checkUI(editor.performKeyEquivalent(with: shortcut) && c.tool == shape)
      drag(a, b)
      checkUI(c.marks.last?.tool == shape)
      checkUI(c.marks.last?.fill.style == (filled ? .solid : .outline))
      editor.choose(.select)
      checkUI(editor.state.lastShape == shape)
      editor.back()
    }
    checkUI(c.png() == output)
    logQA("Shapes share one tool and preserve R, O and F shortcuts and undo")
    await verifyObjectRendering(controller)
    logQA("Object selection, comparison, protected deletion and undo OK")
    logQA(
      "Arrow profiles, curved and double handles, endpoint resize, color, thickness, undo, redo and clean PNG OK"
    )
  }

  @MainActor private func snapshotEditor(_ editor: Editor, _ name: String) async {
    // Let the hosted inspector finish updating before caching the AppKit view.
    try? await Task.sleep(for: .milliseconds(200))
    editor.contentView?.layoutSubtreeIfNeeded()
    documentWindow(editor, name)
  }

  @MainActor private func verifyObjectRendering(_ controller: AppController) async {
    let image = NSImage(cgImage: dashboard(scale: 2, secondGap: 24), size: CGSize(width: 840, height: 480))
    let editor = Editor(image, router: controller)
    defer { editor.close() }
    let canvas = editor.canvas
    editor.setContentSize(CGSize(width: 1200, height: 730))
    editor.makeKeyAndOrderFront(nil)
    editor.contentView?.layoutSubtreeIfNeeded()
    editor.zoomTo(nil)
    editor.choose(.select)
    let arrow = Mark(
      tool: .arrow, a: CGPoint(x: 605, y: 387), b: CGPoint(x: 385, y: 252),
      color: .systemRed, weight: 1.45, style: .solidArrow, bend: CGPoint(x: -25, y: 31))
    let label = Mark(
      tool: .text, a: CGPoint(x: 360, y: 90), b: .zero, color: .systemBlue,
      text: "Build activity", weight: 0.95)
    canvas.marks = [arrow, label]
    canvas.selected = 0
    editor.contentView?.layoutSubtreeIfNeeded()
    await snapshotEditor(editor, "image-editor")
    let frame = Mark(
      tool: .rectangle, a: CGPoint(x: 307, y: 139),
      b: CGPoint(x: 519, y: 219), color: .systemYellow, weight: 1.1)
    canvas.marks.append(frame)
    editor.state.selectObject(2)
    let original = canvas.png()!
    for shape in [AnnotationTool.ellipse, .rectangle] {
      editor.state.chooseShape(shape)
      let updated = canvas.marks[2]
      checkUI(updated.tool == shape && updated.extent == frame.extent && updated.color == frame.color)
      checkUI(updated.weight == frame.weight && canvas.selected == 2 && canvas.marks.count == 3)
      let outline = canvas.png()!
      checkUI((outline == original) == (shape == .rectangle))
      editor.state.shapeFill.style = .solid
      let solid = canvas.png()!
      checkUI(solid != outline)
      for style in [ShapeFill.pixelate, .blur] {
        editor.state.shapeFill.style = style
        editor.state.shapeFill.level = 6
        let fine = canvas.png()!
        editor.state.sliderEditing(true)
        editor.state.shapeFill.level = 12
        editor.state.shapeFill.level = 32
        editor.state.sliderEditing(false)
        let coarse = canvas.png()!
        checkUI(coarse != fine && coarse != solid && coarse != outline)
        if shape == .ellipse {
          let base = NSBitmapImageRep(data: outline)!
          let filtered = NSBitmapImageRep(data: coarse)!
          checkUI(
            base.colorAt(x: 630, y: 530) == filtered.colorAt(x: 630, y: 530),
            "An ellipse must preserve its bounding box corners")
        }
        editor.back()
        checkUI(canvas.png()! == fine)
        editor.forwardMark()
        checkUI(canvas.png()! == coarse)
        editor.state.selectObject(2)
        if (shape == .ellipse && style == .pixelate) || (shape == .rectangle && style == .blur) {
          editor.contentView?.layoutSubtreeIfNeeded()
          await snapshotEditor(editor, style == .pixelate ? "shape-pixelate" : "shape-blur")
        }
      }
      editor.state.shapeFill.style = .outline
      checkUI(canvas.png()! == outline)
    }
    editor.state.shapeFill.style = .pixelate
    checkUI(editor.state.shapeFill.level == 32)
    editor.state.chooseShape(.ellipse)
    checkUI(canvas.marks[2].fill.style == .pixelate)
    editor.state.chooseShape(.rectangle)
    editor.state.shapeFill.style = .outline
    checkUI(canvas.png()! == original)
    editor.choose(.rectangle)
    editor.state.color = Color(nsColor: frame.color)
    editor.state.thickness = frame.weight
    editor.contentView?.layoutSubtreeIfNeeded()
    await snapshotEditor(editor, "editor-shapes")
    logQA("Both geometries, all fills, filter levels, clipped corners, grouped slider undo and redo OK")
    verifyPinchZoom(editor)
    editor.zoomTo(nil)
    verifyFilteredMasks()
    canvas.marks.append(
      Mark(
        tool: .counter, a: CGPoint(x: 335, y: 92), b: .zero,
        color: .systemBlue, text: "1", weight: 1.35))
    canvas.marks.append(
      Mark(
        tool: .blackout, a: CGPoint(x: 559, y: 230),
        b: CGPoint(x: 637, y: 267)))
    let result = NSBitmapImageRep(data: canvas.png()!)!
    checkUI(result.colorAt(x: 1200, y: 460)!.brightnessComponent < 0.01)
    editor.state.objects = true
    editor.state.selectObject(0)
    editor.contentView?.layoutSubtreeIfNeeded()
    await snapshotEditor(editor, "layers")
    editor.state.comparing = true
    await snapshotEditor(editor, "compare")
    editor.state.comparing = false
    editor.state.objects = false
    editor.setContentSize(CGSize(width: 960, height: 480))
    editor.zoomTo(0.7)
    editor.contentView?.layoutSubtreeIfNeeded()
    await snapshotEditor(editor, "editor-compact")
  }

  @MainActor private func verifyFilteredMasks() {
    func sample(_ secret: NSColor) -> RecorteApp.Canvas {
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 160, pixelsHigh: 96,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
      NSColor.gray.setFill()
      CGRect(x: 0, y: 0, width: 160, height: 96).fill()
      secret.setFill()
      CGRect(x: 21, y: 28, width: 16, height: 40).fill()
      NSGraphicsContext.restoreGraphicsState()
      return Canvas(NSImage(cgImage: bitmap.cgImage!, size: .zero))
    }
    let a = sample(.red), b = sample(.green)
    for style in [ShapeFill.blur, .pixelate] {
      let shape = Mark(
        tool: .ellipse, a: CGPoint(x: 5, y: 14), b: CGPoint(x: 150, y: 90),
        fill: ShapeAppearance(style: style))
      let cover = Mark(tool: .blackout, a: CGPoint(x: 20, y: 26), b: CGPoint(x: 38, y: 70))
      for canvas in [a, b] { canvas.marks = [shape] }
      checkUI(a.png()! != b.png()!)
      for canvas in [a, b] { canvas.marks.append(cover) }
      let left = a.png()!, right = b.png()!
      if left != right {
        try! left.write(to: dir.appendingPathComponent("cover-a.png"))
        try! right.write(to: dir.appendingPathComponent("cover-b.png"))
      }
      checkUI(left == right, "Filtered fills must never spread pixels from a blackout: \(style)")
    }
    logQA("Changing a blackout invalidates filtered samples and protects surrounding pixels")
  }

  @MainActor private func verifyPinchZoom(_ editor: Editor) {
    let canvas = editor.canvas
    let original = canvas.png()!
    editor.zoomTo(1.6)
    let location = canvas.convert(
      CGPoint(x: canvas.visibleRect.midX + 53, y: canvas.visibleRect.midY - 19), to: nil)
    func anchor() -> CGPoint {
      let p = canvas.convert(location, from: nil)
      return CGPoint(x: (p.x - canvas.area.minX) / canvas.zoom, y: (p.y - canvas.area.minY) / canvas.zoom)
    }
    let before = anchor()
    for delta: CGFloat in [0.25, -0.2] {
      editor.pinch(delta, at: location)
      let after = anchor()
      checkUI(hypot(before.x - after.x, before.y - after.y) < 1, "Pinch must hold the pointer anchor")
    }
    checkUI(abs(canvas.zoom - 1.6) < 0.001 && canvas.png()! == original)
    editor.pinch(20, at: location)
    checkUI(canvas.zoom == 8)
    editor.pinch(-1, at: location)
    checkUI(canvas.zoom == 0.05)
    editor.zoomTo(0.94)
    logQA("Pinch deltas preserve the pointer anchor, zoom limits and exported pixels")
  }
#endif
