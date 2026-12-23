import MacAdapters
import AppKit
import ImageEditing
import Testing

@testable import RecorteApp

private func sampleImage(white: CGFloat, density: Int = 1) throws -> NSImage {
  let side = 128 * density
  let context = try #require(
    CGContext(
      data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.setFillColor(gray: white, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: side, height: side))
  let pixels = try #require(context.makeImage())
  return NSImage(cgImage: pixels, size: CGSize(width: 128, height: 128))
}

@MainActor private func centerBrightness(_ canvas: Canvas) throws -> CGFloat {
  let png = try #require(canvas.png())
  let image = try #require(NSBitmapImageRep(data: png))
  let sample = try #require(image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2))
  return try #require(sample.usingColorSpace(.deviceRGB)).brightnessComponent
}

@Test @MainActor func copyingAndDraggingUseTheSavedPNGScale() throws {
  for density in [1, 2] {
    let canvas = Canvas(try sampleImage(white: 0.4, density: density))
    let pixels = try #require(canvas.renderedImage())
    let copied = try #require(canvas.png())
    let saved = try #require(pixels.pngData(scale: CGFloat(density)))
    let provider = DragProvider(image: pixels, name: "Example", scale: canvas.imageScale)
    let item = provider.item()
    let dragged = try #require(item.data(forType: .png))
    defer { provider.file?.remove() }
    let file = try #require(item.string(forType: .fileURL).flatMap(URL.init(string:)))
    let staged = try Data(contentsOf: file)
    #expect(staged == dragged)
    for data in [copied, dragged, staged, saved] {
      let decoded = try #require(NSBitmapImageRep(data: data))
      #expect(decoded.pixelsWide == 128 * density)
      #expect(abs(decoded.size.width - 128) < 0.1)
      #expect(abs(decoded.size.height - 128) < 0.1)
    }
  }
}

@Test @MainActor func movedMaskCannotRevealPixelsBeyondItsSample() throws {
  let canvas = Canvas(try sampleImage(white: 1))
  let cached = try sampleImage(white: 0.7)
  for tool in [AnnotationTool.pixelate, .blur] {
    var mask = Mark(tool: tool, a: CGPoint(x: 40, y: 40), b: CGPoint(x: 88, y: 88), effect: cached)
    mask.sampleOrigin = CGPoint(x: 96, y: 0)
    canvas.marks = [mask]
    #expect(try centerBrightness(canvas) < 0.02)
    mask.effect = nil
    canvas.marks = [mask]
    #expect(try centerBrightness(canvas) < 0.02)
  }
}

@Test @MainActor func shapeFiltersFollowInsertedPixelsAndInvalidateOnMove() throws {
  let canvas = Canvas(try sampleImage(white: 0, density: 2))
  let white = try sampleImage(white: 1, density: 2)
  let layer = Mark(tool: .image, a: .zero, b: CGPoint(x: 128, y: 128), effect: white)
  for style in [ShapeFill.blur, .pixelate] {
    var shape = Mark(tool: .rectangle, a: CGPoint(x: 20, y: 20), b: CGPoint(x: 108, y: 108))
    shape.fill.style = style
    canvas.marks = [layer, shape]
    #expect(try centerBrightness(canvas) > 0.95)
    canvas.marks[0].translate(115, 0)
    #expect(try centerBrightness(canvas) < 0.05)
    canvas.marks[0].translate(-115, 0)
    #expect(try centerBrightness(canvas) > 0.95)
  }
}

@Test @MainActor func recordingFailureRecoversNonemptyPartsWithoutOverwritingFiles() throws {
  let fm = FileManager.default
  let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: folder) }
  let original = folder.appendingPathComponent("Take.mov")
  let first = folder.appendingPathComponent(".first.mov")
  let second = folder.appendingPathComponent(".second.mov")
  let empty = folder.appendingPathComponent(".empty.mov")
  try Data([10]).write(to: original)
  try Data([20]).write(to: first)
  try Data([30]).write(to: second)
  try Data().write(to: empty)
  let recovery = RecordingRecovery(
    CocoaError(.fileWriteUnknown),
    files: [first, second, first, empty], name: "Take")
  #expect(recovery.urls.map(\.lastPathComponent) == ["Take (2).mov", "Take (3).mov"])
  #expect(try recovery.urls.map { try Data(contentsOf: $0) } == [Data([20]), Data([30])])
  #expect(try Data(contentsOf: original) == Data([10]))
  #expect(!fm.fileExists(atPath: empty.path))
  #expect(recovery.urls.allSatisfy { recovery.recoverySuggestion?.contains($0.path) == true })
}

@Test @MainActor func rejectedDropPreservesDocumentAndUndoHistory() throws {
  let base = try sampleImage(white: 0.1, density: 2)
  let canvas = Canvas(base)
  let addition = try sampleImage(white: 1)
  let original = try #require(canvas.png())
  let frame = CGRect(origin: .zero, size: base.size)
  let huge = ScreenshotLayout(original: frame, extra: CGRect(x: 0, y: 0, width: 5000, height: 5000))
  var changes = 0
  canvas.documentChanged = { changes += 1 }
  #expect(!canvas.addImage(addition, layout: huge))
  #expect(changes == 0)
  canvas.expandsImages = true
  // Without an editor window the reframe cannot be committed.
  let expansion = ScreenshotLayout(original: frame, extra: frame.offsetBy(dx: frame.width, dy: 0))
  #expect(!canvas.addImage(addition, layout: expansion))
  #expect(!canvas.history.canUndo && canvas.marks.isEmpty)
  #expect(canvas.png() == original)
  canvas.expandsImages = false
  let layout = ScreenshotLayout(original: frame, extra: frame)
  #expect(canvas.addImage(addition, layout: layout))
  #expect(canvas.history.canUndo && canvas.marks.count == 1)
  #expect(try centerBrightness(canvas) > 0.95)
}

@Test func restartWaitsForConfirmationAndResumePreservesSegments() throws {
  let fm = FileManager.default
  let file = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? fm.removeItem(at: file) }
  try Data([73]).write(to: file)
  var take = RecordingTake()
  take.append(file)
  take.started()
  #expect(take.parts == [file])
  take.requestRestart()
  #expect(take.parts == [file])
  #expect(try Data(contentsOf: file) == Data([73]))
  take.started()
  #expect(take.parts.isEmpty && !fm.fileExists(atPath: file.path))
  try Data([86]).write(to: file)
  take.append(file)
  take.joined()
  #expect(take.parts.isEmpty)
  #expect(try Data(contentsOf: file) == Data([86]))
}

@Test @MainActor func repeatedSensitiveRegionsSurviveMovingEitherMaskAndDeletion() throws {
  for scale in [1, 2] {
    let canvas = Canvas(try sampleImage(white: 1, density: scale))
    let a = CGRect(x: 8, y: 48, width: 24, height: 32)
    let b = a.offsetBy(dx: 64, dy: 0)
    canvas.applyMasks([a], kind: .blackout, sensitive: true, relatedText: [b])
    canvas.applyMatches()
    #expect(canvas.unreviewedSensitiveMask == nil)
    for i in [0, 1] {
      canvas.selectMasks([i])
      canvas.translateMasks(CGPoint(x: 0, y: 40), dragging: false)
      #expect(canvas.unreviewedSensitiveMask != nil)
      canvas.translateMasks(CGPoint(x: 0, y: -40), dragging: false)
      #expect(canvas.unreviewedSensitiveMask == nil)
    }
    canvas.marks.removeFirst()
    #expect(canvas.unreviewedSensitiveMask != nil)
  }
}

@Test @MainActor func filtersTrackChangesBelowTheMask() throws {
  for scale in [1, 2] {
    let canvas = Canvas(try sampleImage(white: 0, density: scale))
    let white = try sampleImage(white: 1)
    for tool in [AnnotationTool.pixelate, .blur] {
      canvas.marks = [Mark(tool: .image, a: .zero, b: CGPoint(x: 128, y: 128), effect: white)]
      canvas.applyMasks([CGRect(x: 40, y: 40, width: 48, height: 48)], kind: tool)
      #expect(try centerBrightness(canvas) > 0.95)
      canvas.moveImage(0, to: CGRect(x: 127, y: 0, width: 128, height: 128))
      #expect(try centerBrightness(canvas) < 0.05)
      canvas.marks[0].translate(-127, 0)
      #expect(try centerBrightness(canvas) > 0.95)
      canvas.marks.removeFirst()
      #expect(try centerBrightness(canvas) < 0.05)
    }
  }
}

@Test @MainActor func horizontalFailureNeedsExplicitPartialDelivery() throws {
  let session = ScrollSession()
  session.sideways = true
  let frame = try #require(sampleImage(white: 1).cgImage(forProposedRect: nil, context: nil, hints: nil))
  var document = session.document
  let first = document.append(frame, alignment: nil)
  session.accept(first, document, image: frame, thumbnail: frame)
  session.accept(.failed, document, image: nil, thumbnail: nil)
  var delivered = 0
  session.onCapture = { _ in delivered += 1 }
  session.finish()
  #expect(!session.closed && session.partial)
  #expect(delivered == 0)
  session.toggleDirection()
  #expect(session.sideways && session.count == 1)
  session.close()
}

@Test @MainActor func maskToolRevealsPropertiesWithoutStartingAScan() {
  let state = EditorState()
  for effect in [AnnotationTool.blackout, .pixelate, .blur] {
    state.inspectorVisible = false
    state.objects = true
    state.sidebar = true
    state.select(effect)
    #expect(state.inspectorVisible && !state.objects && !state.sidebar)
    #expect(state.activeTool == effect && state.privacy == nil)
    state.select(.arrow)
    #expect(!state.showingMasks && state.lastMask == effect)
  }
}

@Test @MainActor func missingAutoPermissionKeepsManualCapture() {
  let session = ScrollSession()
  session.count = 3
  session.authorizeAuto = { false }
  var hints = 0
  var dismiss: (() -> Void)?
  session.showScrollingGuide = { done in
    hints += 1; dismiss = done
  }
  let target = ScrollTarget(pid: 42, window: 12)
  session.targetAt = { _ in target }
  session.request = { _ in Issue.record("Sampled the permission guide or Settings") }
  var events = 0
  session.postWheel = { _, _, _, _ in
    events += 1; return true
  }
  session.toggleAuto()
  session.toggleAuto()
  session.tick()
  #expect(hints == 1 && events == 0 && session.needsAccessibility)
  #expect(session.accessPause == .guide)
  dismiss?()
  session.tick()
  session.finish()
  #expect(session.accessPause == .waitingForUser && !session.finishing)
  session.targetAt = { _ in ScrollTarget(pid: 2, window: 3) }
  #expect(!session.resumeAfterGuide())
  session.targetAt = { _ in target }
  #expect(session.resumeAfterGuide())
  #expect(session.statusText == L("Auto needs Accessibility. Scroll manually."))
  #expect(!session.closed && !session.automatic && session.count == 3)
  session.close()
  session.close()
  #expect(hints == 1)
}

@Test @MainActor func autoGuideDropsPendingFrameAndRechecksScreenAccess() async throws {
  let session = ScrollSession()
  session.count = 3
  var allowed = true
  session.screenStillAllowed = { allowed }
  session.authorizeAuto = { false }
  var dismiss: (() -> Void)?
  session.showScrollingGuide = { dismiss = $0 }
  var pending: ((CGImage?) -> Void)?
  session.request = { pending = $0 }
  session.tick()
  session.toggleAuto()
  let deliver = try #require(pending)
  deliver(nil)
  for _ in 0..<100 where session.working { try await Task.sleep(for: .milliseconds(5)) }
  #expect(!session.working && !session.paused && session.count == 3)
  allowed = false
  let complete = try #require(dismiss)
  complete()
  #expect(session.closed && !session.automatic)
}

@Test(arguments: [true, false])
@MainActor func autoAfterGuideNeverAdoptsSettings(known: Bool) {
  let session = ScrollSession()
  defer { session.close() }
  session.count = 3
  session.authorizeAuto = { false }
  let page = ScrollTarget(pid: 100, window: 33)
  let settings = ScrollTarget(pid: 200, window: 44)
  session.targetAt = { _ in known ? page : nil }
  session.toggleAuto()
  session.authorizeAuto = { true }
  var reads = 0
  session.targetAt = { _ in
    reads += 1
    return known && reads == 1 ? page : settings
  }
  session.postWheel = { _, _, _, _ in
    Issue.record("Scrolled Settings"); return true
  }
  session.request = { _ in Issue.record("Sampled Settings") }
  session.toggleAuto()
  session.tick()
  #expect(!session.automatic && session.paused && session.count == 3)
  #expect(session.partial == !known)
}
