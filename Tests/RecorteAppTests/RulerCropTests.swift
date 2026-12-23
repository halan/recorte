import AppKit
import Capture
import Testing
@testable import RecorteApp

@Test(arguments: [1.0, 2.0])
func cleanRulerCropsRespectOriginOrderAndPhysicalPixels(scale: CGFloat) throws {
  let bounds = CGRect(x: 0, y: 0, width: 320, height: 200)
  let top = CGRect(x: 16, y: 135, width: 91, height: 29)
  let bottom = CGRect(x: 200, y: 2, width: 80, height: 40)
  var board = RulerBoard()
  board.add(.object(top))
  board.add(.guide(horizontal: false, position: 35))
  board.add(.distance(CGRect(x: 20, y: 145, width: 30, height: 0)))
  board.add(.object(bottom))
  let pointer = CGPoint(x: 35, y: 141)
  #expect(board.captureRects(at: pointer, all: false, padding: 0, in: bounds) == [top])
  #expect(board.object(at: nil) == bottom)
  let both = board.captureRects(at: nil, all: true, padding: 8, in: bounds)
  #expect(both == [top.insetBy(dx: -8, dy: -8), bottom])
  let ctx = try #require(
    CGContext(
      data: nil, width: Int(bounds.width * scale),
      height: Int(bounds.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.scaleBy(x: scale, y: scale)
  ctx.setFillColor(gray: 1, alpha: 1)
  ctx.fill(bounds)
  ctx.setFillColor(gray: 0, alpha: 1)
  ctx.fill(top)
  let frame = try #require(ctx.makeImage())
  let crops = try #require(RulerCrop.encode(both, from: frame, display: bounds.size))
  #expect(crops.map(\.rect) == both)
  for (index, crop) in crops.enumerated() {
    let rep = try #require(NSBitmapImageRep(data: crop.png))
    #expect(rep.pixelsWide == Int(crop.rect.width * scale))
    #expect(rep.pixelsHigh == Int(crop.rect.height * scale))
    let color = try #require(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2))
    #expect(color.redComponent == CGFloat(index))
    #expect(rep.colorAt(x: 0, y: 0)?.redComponent == 1)
  }
}

@Test func rulerOutlineConvergesWithoutOvershootOrReducedMotionDelay() {
  let raw = CGRect(x: 0, y: 10, width: 380, height: 220)
  let target = CGRect(x: 24, y: 27, width: 180, height: 120)
  var previous = raw
  for i in 0...20 {
    let t = CGFloat(i) / 20
    let frame = RulerContraction.frame(from: raw, to: target, progress: t, reduced: false)
    #expect(previous.contains(frame) && frame.contains(target))
    #expect(RulerContraction.frame(from: raw, to: target, progress: t, reduced: true) == target)
    previous = frame
  }
  #expect(previous == target)
}

@Test @MainActor func renderRulerObjectProof() throws {
  guard let folder = ProcessInfo.processInfo.environment["RECORTE_RENDER_COMPONENTS"] else { return }
  let directory = URL(fileURLWithPath: folder, isDirectory: true)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  let defaults = UserDefaults.standard
  let saved = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
  defer { defaults.setVolatileDomain(saved, forName: UserDefaults.argumentDomain) }
  var prefs = saved
  prefs["rulerSnap"] = true
  defaults.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
  for width in [360, 720] {
    let frame = CGRect(x: 0, y: 0, width: width, height: width == 360 ? 260 : 390)
    let ctx = try #require(
      CGContext(
        data: nil, width: width * 2, height: Int(frame.height * 2),
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    ctx.scaleBy(x: 2, y: 2)
    NSColor(srgbRed: 0.92, green: 0.94, blue: 0.97, alpha: 1).setFill()
    frame.fill()
    let card = CGRect(x: frame.midX - 114, y: frame.midY - 62, width: 228, height: 124)
    NSColor(srgbRed: 0.08, green: 0.13, blue: 0.24, alpha: 1).setFill()
    NSBezierPath(roundedRect: card, xRadius: 16, yRadius: 16).fill()
    ("Builds" as NSString).draw(
      at: CGPoint(x: card.minX + 20, y: card.maxY - 34),
      withAttributes: [
        .font: NSFont.systemFont(ofSize: 16, weight: .semibold), .foregroundColor: NSColor.white,
      ])
    NSColor.systemMint.setFill()
    for i in 0..<16 {
      let bar = CGRect(
        x: card.minX + 20 + CGFloat(i) * 12, y: card.minY + 18, width: 8,
        height: CGFloat(12 + (i * 31) % 48))
      NSBezierPath(roundedRect: bar, xRadius: 2, yRadius: 2).fill()
    }
    let snapshot = try #require(ctx.makeImage())
    let map = try #require(EdgeMap(snapshot, width: frame.width, rulerTolerance: .medium))
    let fit = map.preview(
      from: CGPoint(x: 28, y: 44),
      to: CGPoint(x: frame.width - 28, y: frame.height - 44), intent: .measure)
    #expect(fit.box == card)
    let view = RegionView(frame: frame)
    view.ruler = true
    view.freeze = true
    view.snapshot = snapshot
    view.board.add(.object(fit.box))
    view.pointer = CGPoint(x: frame.midX, y: frame.midY)
    view.objectPadding = 8
    view.drawRegion()
    let proof = try #require(ctx.makeImage()?.pngData(scale: 2))
    try proof.write(to: directory.appendingPathComponent("ruler-object-\(width).png"))
    let clean = try #require(
      RulerCrop.encode(view.cleanRects(all: false), from: snapshot, display: frame.size)?.first)
    try clean.png.write(to: directory.appendingPathComponent("ruler-output.png"))
  }
}

@Test @MainActor func rulerGestureAndExportWithoutAWindow() throws {
  let bounds = CGRect(x: 0, y: 0, width: 500, height: 360)
  let target = CGRect(x: 190, y: 130, width: 120, height: 100)
  let view = RegionView(frame: bounds)
  let defaults = UserDefaults.standard
  let saved = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
  defer { defaults.setVolatileDomain(saved, forName: UserDefaults.argumentDomain) }
  var prefs = saved
  prefs["rulerSnap"] = true
  defaults.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
  view.ruler = true
  let ctx = try #require(
    CGContext(
      data: nil, width: 1000, height: 720, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.scaleBy(x: 2, y: 2)
  ctx.setFillColor(gray: 1, alpha: 1)
  ctx.fill(bounds)
  ctx.setFillColor(gray: 0, alpha: 1)
  ctx.fill(target)
  view.snapshot = ctx.makeImage()
  func mouse(_ type: NSEvent.EventType, _ p: CGPoint, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.mouseEvent(
      with: type, location: p, modifierFlags: flags, timestamp: 0,
      windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
  }
  let first = CGPoint(x: 380, y: 180)
  view.mouseDown(with: mouse(.leftMouseDown, first))
  for i in 1...32 {
    let a = CGFloat(i) * .pi / 16
    let point = CGPoint(x: 250 + 130 * cos(a), y: 180 + 110 * sin(a))
    view.mouseDragged(with: mouse(.leftMouseDragged, point))
  }
  #expect(view.proposal?.box == target)
  view.mouseUp(with: mouse(.leftMouseUp, first))
  #expect(view.board.objects == [target])
  let loose = CGRect(x: 105, y: 64, width: 280, height: 224)
  let end = CGPoint(x: loose.maxX, y: loose.maxY)
  view.mouseDown(with: mouse(.leftMouseDown, loose.origin))
  view.mouseDragged(with: mouse(.leftMouseDragged, end))
  #expect(view.box == target)
  view.mouseUp(with: mouse(.leftMouseUp, end, .option))
  #expect(view.board.objects == [target, loose])
  var exported = [RulerCrop]()
  view.captureObjects = { exported = $0 }
  func key(_ flags: NSEvent.ModifierFlags) throws {
    let event = try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: flags,
        timestamp: 0, windowNumber: 0, context: nil, characters: "\r",
        charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
    view.keyDown(with: event)
  }
  try key(.shift)
  #expect(exported.isEmpty)
  view.confirmRulerAccess = { true }
  try key([])
  #expect(exported.map(\.rect) == [loose])
  try key(.shift)
  #expect(exported.map(\.rect) == [target, loose])
  exported.removeAll()
  view.confirmRulerAccess = { false }
  try key([])
  try key(.shift)
  #expect(exported.isEmpty)
  view.rulerCommand(.undo)
  #expect(view.board.objects == [target])
}
