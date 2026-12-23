import AppKit
import ImageEditing
import Testing
@testable import RecorteApp

@MainActor
struct SmartRepairTests {
  private func bitmap() throws -> CGContext {
    try #require(
      CGContext(
        data: nil, width: 160, height: 120, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  }

  @Test(arguments: [1.0, 2.0])
  func movedStrokesLeaveNoFaintPixelsInPNG(scale: CGFloat) throws {
    let context = try bitmap()
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 160, height: 120))
    context.setFillColor(gray: 0, alpha: 1)
    context.fill(CGRect(x: 90, y: 70, width: 8, height: 8))
    let expected = try #require(PixelTools(context.makeImage()!))
    // Partial coverage at the ends of the glyph is below the inspector contrast threshold.
    context.setFillColor(gray: 0, alpha: 0.04)
    context.fill(CGRect(x: 23, y: 69, width: 5, height: 22))
    context.setFillColor(gray: 0, alpha: 1)
    context.fill(CGRect(x: 23, y: 70, width: 5, height: 20))
    let source = try #require(context.makeImage())
    let tools = try #require(PixelTools(source))
    let canvas = Canvas(NSImage(cgImage: source, size: source.pointSize(at: scale)))
    let selection = CGRect(x: 10, y: 20, width: 70, height: 46)
    canvas.marks = try #require(PixelAction.move.layers(tools: tools, selection: selection, scale: scale))
    try #require(canvas.marks.count == 2)
    canvas.marks[1].translate(0, -40 / scale)
    // Build the reference independently by moving every original stroke pixel.
    let reference = try bitmap()
    reference.draw(expected.image, in: expected.bounds)
    let stroke = try #require(source.cropping(to: CGRect(x: 23, y: 29, width: 5, height: 22)))
    reference.draw(stroke, in: CGRect(x: 23, y: 29, width: 5, height: 22))
    let png = try #require(canvas.png())
    let result = try #require(PixelTools(NSBitmapImageRep(data: png)!.cgImage!))
    let moved = try #require(PixelTools(reference.makeImage()!))
    #expect(result.diff(moved)?.changed == 0)
  }

  @Test
  func eraseDoesNotStretchIsolatedEdgeNoiseAcrossFlatBackground() throws {
    let context = try bitmap()
    context.setFillColor(gray: 0.12, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 160, height: 120))
    let box = CGRect(x: 30, y: 30, width: 100, height: 60)
    let expected = try #require(PixelTools(context.makeImage()!.cropping(to: box)!))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 55, y: 48, width: 48, height: 24))
    context.fill(CGRect(x: 29, y: 65, width: 1, height: 1))
    let tools = try #require(PixelTools(context.makeImage()!))
    let patch = try #require(PixelTools(tools.repair(box)!))
    #expect(patch.diff(expected)?.changed == 0)
  }

  @Test(arguments: [2.03, 3.06])
  func erasedPatchHasNoSeamAtFractionalZoom(zoom: CGFloat) throws {
    let context = try bitmap()
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 160, height: 120))
    let expected = try #require(PixelTools(context.makeImage()!))
    let box = CGRect(x: 9, y: 7, width: 36, height: 26)
    let original = try bitmap()
    original.setFillColor(gray: 1, alpha: 1)
    original.fill(CGRect(x: 0, y: 0, width: 160, height: 120))
    original.setFillColor(gray: 0, alpha: 1)
    original.fill(box)
    let source = try #require(original.makeImage())
    let tools = try #require(PixelTools(source))
    let selection = CGRect(x: 9, y: 87, width: 36, height: 26)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    context.translateBy(x: 0.4, y: 0.7)
    context.scaleBy(x: zoom, y: zoom)
    context.interpolationQuality = .high
    let canvas = Canvas(NSImage(cgImage: source, size: expected.bounds.size))
    canvas.marks = try #require(PixelAction.erase.layers(tools: tools, selection: selection, scale: 1))
    canvas.drawPreview(in: context)
    let result = try #require(PixelTools(context.makeImage()!))
    #expect(result.diff(expected)?.changed == 0)
    let png = try #require(canvas.png())
    let exported = try #require(PixelTools(NSBitmapImageRep(data: png)!.cgImage!))
    #expect(exported.diff(expected)?.changed == 0)

    // A cached preview must follow Compare, edits to an existing patch and undo.
    canvas.comparing = true
    canvas.drawPreview(in: context)
    let comparison = try #require(PixelTools(context.makeImage()!))
    #expect(comparison.diff(expected)?.changed != 0)
    canvas.comparing = false
    canvas.marks[0].translate(50, 0)
    canvas.drawPreview(in: context)
    let changed = try #require(PixelTools(context.makeImage()!))
    #expect(changed.diff(comparison)?.changed == 0)
    canvas.marks[0].translate(-50, 0)
    canvas.drawPreview(in: context)
    let restored = try #require(PixelTools(context.makeImage()!))
    #expect(restored.diff(expected)?.changed == 0)
  }

  @Test(arguments: [1.0, 2.0])
  func copyUsesVisiblePixelsAndEffectsAlwaysStartFromTheOriginal(scale: CGFloat) throws {
    let context = try bitmap()
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 160, height: 120))
    let source = try #require(context.makeImage())
    let canvas = Canvas(NSImage(cgImage: source, size: source.pointSize(at: scale)))
    canvas.marks = [
      Mark(
        tool: .blackout, a: CGPoint(x: 15, y: 31), b: CGPoint(x: 28, y: 40),
        color: .black)
    ]
    let box = CGRect(x: 10, y: 24, width: 28, height: 20)
    let pixels = canvas.copyPixels(in: box)
    #expect(pixels == CGRect(x: 10 * scale, y: 120 - 44 * scale, width: 28 * scale, height: 20 * scale))
    let rendered = try #require(canvas.renderedImage(framed: false))
    let tools = try #require(PixelTools(rendered))
    let layers = try #require(PixelAction.copy.layers(tools: tools, selection: pixels, scale: scale))
    try #require(layers.count == 1)
    var copy = layers[0]
    #expect(copy.extent == box && !copy.replacesPixels)
    let plain = try #require(copy.effect)
    func bitmapOfCopy(_ mark: Mark) throws -> PixelTools {
      let cg = try #require(mark.effect?.cgImage(forProposedRect: nil, context: nil, hints: nil))
      return try #require(PixelTools(cg))
    }
    let unfiltered = try bitmapOfCopy(copy)
    let expected = try #require(PixelTools(rendered.cropping(to: pixels)!))
    #expect(unfiltered.diff(expected)?.changed == 0)
    let blank = try #require(PixelTools(source.cropping(to: pixels)!))
    #expect(unfiltered.diff(blank)?.changed != 0)
    copy.translate(40, 0)
    for style in [AreaEffect.Style.blur, .pixelate, .simplify] {
      let settings = AreaEffect(style: style, level: 5)
      let applied = copy.applyAreaEffect(settings)
      try #require(applied)
      #expect(copy.areaCopy?.original === plain)
      let fresh = try #require(
        PixelAction.copy.layers(
          tools: tools, selection: pixels,
          scale: scale, effect: settings)?.first)
      let actual = try bitmapOfCopy(copy)
      let reference = try bitmapOfCopy(fresh)
      #expect(actual.diff(reference)?.changed == 0)
      #expect(actual.diff(unfiltered)?.changed != 0)
      #expect(copy.extent == box.offsetBy(dx: 40, dy: 0))
    }
    canvas.marks.append(copy)
    let data = try PropertyListEncoder().encode(ImageProject(canvas))
    let project = try PropertyListDecoder().decode(ImageProject.self, from: data)
    var restored = try #require(project.marks.last)
    let cleared = restored.applyAreaEffect(AreaEffect())
    try #require(cleared)
    let reset = try bitmapOfCopy(restored)
    #expect(reset.diff(expected)?.changed == 0)
    canvas.marks[1] = restored
    let final = try #require(canvas.renderedImage(framed: false))
    for x in [0, 40] {
      let region = pixels.offsetBy(dx: CGFloat(x) * scale, dy: 0)
      let part = try #require(PixelTools(final.cropping(to: region)!))
      #expect(part.diff(expected)?.changed == 0)
    }
  }

  @Test
  func squareCopyGestureCanBeCancelledWithoutChangingTheDocument() throws {
    #expect(AnnotationTool.drawingTools.first == .copyArea)
    #expect(AnnotationTool.allCases.filter { $0.presentation.shortcut == "c" } == [.copyArea])
    let image = try #require(bitmap().makeImage())
    let canvas = Canvas(NSImage(cgImage: image, size: CGSize(width: 160, height: 120)))
    canvas.tool = .copyArea
    canvas.zoom = 2
    canvas.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
    func event(_ kind: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
      NSEvent.mouseEvent(
        with: kind, location: CGPoint(x: x, y: y), modifierFlags: .shift,
        timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    canvas.mouseDown(with: event(.leftMouseDown, 120, 140))
    canvas.mouseDragged(with: event(.leftMouseDragged, 60, 108))
    #expect(canvas.copySelection == CGRect(x: 30, y: 40, width: 30, height: 30))
    #expect(canvas.marks.isEmpty)
    let escape = try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: 0, windowNumber: 0, context: nil, characters: "\u{1B}",
        charactersIgnoringModifiers: "\u{1B}",
        isARepeat: false, keyCode: 53))
    canvas.keyDown(with: escape)
    canvas.mouseUp(with: event(.leftMouseUp, 60, 108))
    #expect(canvas.copySelection == nil && !canvas.dragging && canvas.marks.isEmpty)
  }
}
