#if DEBUG
  import AppKit
  import ImageEditing
  @testable import RecorteApp

  @MainActor
  func markerSample() -> NSImage {
    let sample = NSImage(size: CGSize(width: 824, height: 406))
    sample.lockFocus()
    defer { sample.unlockFocus() }
    NSColor.white.setFill()
    CGRect(origin: .zero, size: sample.size).fill()
    let dark = NSColor(srgbRed: 0.10, green: 0.14, blue: 0.24, alpha: 1)
    let accent = NSColor(srgbRed: 0.27, green: 0.28, blue: 0.85, alpha: 1)
    func line(_ value: String, y: CGFloat, font: NSFont, color: NSColor) {
      (value as NSString).draw(
        at: CGPoint(x: 55, y: y),
        withAttributes: [
          .font: font, .foregroundColor: color,
        ])
    }
    line(
      "FIELD NOTES     /     04", y: 337, font: .systemFont(ofSize: 15, weight: .bold),
      color: accent)
    line("Making a print", y: 264, font: .systemFont(ofSize: 46, weight: .bold), color: dark)
    let body = NSFont.systemFont(ofSize: 25)
    line("Start with a sheet of cotton paper.", y: 197, font: body, color: dark)
    line("Place a leaf on the paper and cover it with glass.", y: 153, font: body, color: dark)
    line("Expose the paper to sunlight for ten minutes.", y: 109, font: body, color: dark)
    line("Rinse gently and leave the print to dry.", y: 65, font: body, color: dark)
    return sample
  }

  @MainActor
  func verifyMarker(_ controller: AppController) async {
    controller.show(markerSample())
    let editor = controller.windows.openWindows.last as! Editor
    let canvas = editor.canvas
    let oldInk = canvas.ink
    editor.choose(.highlighter)
    await expectEventually("Highlighter has finished locating words") { !editor.state.locatingText }
    let rgb = canvas.ink.usingColorSpace(.sRGB)!
    checkUI(
      rgb.redComponent > 0.9 && rgb.greenComponent > 0.7 && rgb.blueComponent < 0.2,
      "Expected yellow marker ink, found \(rgb) for \(canvas.tool)")

    func stroke(_ from: CGPoint, _ to: CGPoint, modifiers: NSEvent.ModifierFlags = []) {
      for (kind, position) in [
        (NSEvent.EventType.leftMouseDown, from), (.leftMouseDragged, to), (.leftMouseUp, to),
      ] {
        let point = CGPoint(
          x: canvas.area.minX + position.x * canvas.zoom,
          y: canvas.area.minY + position.y * canvas.zoom)
        let event = NSEvent.mouseEvent(
          with: kind, location: canvas.convert(point, to: nil),
          modifierFlags: modifiers, timestamp: 0, windowNumber: editor.windowNumber, context: nil,
          eventNumber: 0, clickCount: 1, pressure: 1)!
        editor.deliverTestGesture(event)
      }
    }

    stroke(CGPoint(x: 299, y: 212), CGPoint(x: 428, y: 209))
    checkUI(canvas.marks.count == 1, "The highlighter did not receive the gesture")
    let regions = canvas.marks.last!.textRegions
    precondition(regions.count == 1 && regions[0].height > 8 && regions[0].height < 50)
    let first = canvas.png()!
    editor.back()
    precondition(canvas.marks.isEmpty)
    editor.forwardMark()
    precondition(canvas.png() == first)
    stroke(CGPoint(x: 220, y: 124), CGPoint(x: 530, y: 104), modifiers: .shift)
    precondition(canvas.marks.last!.a.y == canvas.marks.last!.b.y)
    stroke(CGPoint(x: 45, y: 15), CGPoint(x: 245, y: 31), modifiers: .option)
    precondition(canvas.marks.last!.markerMode == .freehand)
    editor.back()
    editor.back()
    stroke(CGPoint(x: 303, y: 124), CGPoint(x: 530, y: 123))
    try! canvas.png()!.write(to: dir.appendingPathComponent("highlighter-output.png"))
    documentWindow(editor, "highlighter")
    editor.choose(.arrow)
    precondition(canvas.ink.usingColorSpace(.sRGB) == oldInk.usingColorSpace(.sRGB))
    logQA(
      "Highlighter snaps to text, supports Shift and Option, restores pen settings and exports after undo and redo"
    )
  }
#endif
