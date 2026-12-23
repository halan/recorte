import AppKit
import Testing
import Capture

@testable import RecorteApp

@Test(arguments: [false, true], [0.75, 1.0, 1.4, 1.5])
func previewStackStaysOnItsDisplayAndClosesGaps(right: Bool, scale: Double) {
  let display = CGRect(x: -1440, y: 96, width: 1440, height: 720)
  for percent in -1...21 {
    let layout = PreviewStack(scale: scale, right: right, overlap: percent)
    let frames = layout.frames(count: 100, in: display)
    #expect(layout.frames(count: 0, in: display).isEmpty)
    #expect(layout.frames(count: 1, in: display) == Array(frames.prefix(1)))
    #expect(frames.first?.minY == 114)
    #expect(frames.first?.minX == (right ? -18 - layout.size.width : -1422))
    #expect(!frames.isEmpty && frames.count < 100)
    #expect(frames.allSatisfy { display.contains($0) && $0.size == layout.size })
    let limit = CGFloat(min(20, max(0, percent))) * layout.size.height / 100
    for (a, b) in zip(frames, frames.dropFirst()) {
      #expect(a.minX == b.minX)
      #expect(a.maxY - b.minY == (percent <= 0 ? -8 : floor(limit)))
      #expect(a.maxY - b.minY <= layout.size.height * 0.2)
    }
  }
}

@Test(arguments: [false, true], [CGFloat(1), CGFloat(2)])
func restoreTabStaysOnThePhysicalBottomEdge(right: Bool, density: CGFloat) {
  for origin in [CGPoint.zero, CGPoint(x: -1512, y: -982)] {
    let screen = CGRect(origin: origin, size: CGSize(width: 1512, height: 982))
    let card = CGRect(
      x: right ? screen.maxX - 256 : screen.minX + 40, y: screen.minY + 100,
      width: 216, height: 136)
    for dock in [CGFloat(0), 78, 132] {
      let visible = CGRect(
        x: screen.minX, y: screen.minY + dock, width: screen.width,
        height: screen.height - dock - 33)
      let tab = PreviewStack.tabFrame(for: card, display: screen, visible: visible)
      #expect(screen.contains(tab))
      #expect(tab.minX == card.minX)
      #expect(tab.minY == screen.minY)
      #expect((visible.minY - tab.minY) * density == dock * density)
      #expect(tab.height * density == PreviewStack.tabHeight * density && tab.height >= 32)
      let side = CGRect(
        x: screen.minX + (right ? 0 : dock), y: screen.minY,
        width: screen.width - dock, height: screen.height - 33)
      #expect(side.contains(PreviewStack.tabFrame(for: card, display: screen, visible: side)))
    }
  }
}

@Test(arguments: [true, false])
func aWideScreenNeverAddsASecondPreviewColumn(right: Bool) {
  let layout = PreviewStack(scale: 1, right: right, overlap: 20)
  let area = CGRect(x: -710, y: 134, width: 5120, height: 280)
  let cards = layout.frames(count: 5, in: area)
  #expect(cards.count == 1)
  #expect(cards.first?.minX == (right ? area.maxX - 234 : area.minX + 18))
  let taller = CGRect(x: area.minX, y: area.minY, width: area.width, height: 281)
  #expect(layout.frames(count: 5, in: taller).count == 2)
  let separate = PreviewStack(scale: 1, right: right, overlap: 0)
  #expect(separate.frames(count: 5, in: taller).count == 1)
}

@Test func waitingPreviewsReappearInCaptureOrderAsSpaceOpens() {
  let layout = PreviewStack(scale: 1, right: false, overlap: 20)
  var area = CGRect(x: 0, y: 0, width: 1440, height: 281)
  var cards = [1, 2, 3, 4]
  func visible() -> [Int] {
    layout.placements(oldestFirst: cards, in: area).compactMap { $0.frame == nil ? nil : $0.item }
  }
  let all = layout.placements(oldestFirst: cards, in: area)
  #expect(all.filter { $0.frame == nil }.map { $0.item } == [2, 1])
  #expect(visible() == [4, 3])
  cards.remove(at: 2)
  #expect(visible() == [4, 2])
  area.size.height += 109
  #expect(visible() == [4, 2, 1])
  area.size.height -= 109
  cards.removeLast()
  #expect(visible() == [2, 1])
}

@Test func areaCaptureKeepsPreviewsWhileWholeDisplaysStayClean() {
  #expect(!CaptureTarget.region(CGRect(x: 2, y: 3, width: 45, height: 67)).excludesPreviewCards)
  #expect(CaptureTarget.display(1).excludesPreviewCards)
  #expect(CaptureTarget.allDisplays(2).excludesPreviewCards)
}

@MainActor @Test func previewIdentitySurvivesCollectionDecodingWithoutMergingSeparateShots() throws {
  let suite = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set(true, forKey: "history")
  defaults.set(true, forKey: "omitMetadata")
  defaults.set(5, forKey: "historyCapacity")
  let library = HistoryModel(defaults: defaults)
  let pixels = try #require(
    NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 12, pixelsHigh: 6, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
  let png = try #require(pixels.representation(using: .png, properties: [:]))
  let original = try #require(NSImage(data: png))
  let other = try #require(NSImage(data: png))
  #expect(library.sameCapture(original, original))
  #expect(!library.sameCapture(original, other))
  library.add(png, image: original, origin: CaptureDetails())
  let shot = try #require(library.shots.first)
  let restored = try #require(library.image(shot))
  #expect(restored !== original && library.sameCapture(original, restored))
  library.add(png, image: other, origin: CaptureDetails())
  #expect(!library.sameCapture(original, other))
  let restoredAgain = try #require(library.image(shot))
  #expect(library.sameCapture(restored, restoredAgain))
}

@Test func previewPreferencesPreserveOverlapWhenDisabled() throws {
  let name = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: name))
  defer { defaults.removePersistentDomain(forName: name) }
  #expect(PreviewStack(defaults: defaults).size == CGSize(width: 216, height: 136))
  let layout = PreviewStack(defaults: defaults)
  #expect(layout.overlap == 20)
  let cards = layout.frames(count: 2, in: CGRect(x: 0, y: 0, width: 800, height: 600))
  #expect(cards[0].intersection(cards[1]).height == 27)
  defaults.set(10, forKey: "previewOverlapPercent")
  #expect(PreviewStack(defaults: defaults).overlap == 10)
  defaults.set(6, forKey: "previewOverlapPercent")
  defaults.set(1.5, forKey: "previewScale")
  defaults.set(true, forKey: "previewOverlapDisabled")
  #expect(PreviewStack(defaults: defaults).overlap == 0)
  #expect(PreviewStack(defaults: defaults).size == CGSize(width: 324, height: 204))
  defaults.set(false, forKey: "previewOverlapDisabled")
  #expect(PreviewStack(defaults: defaults).overlap == 6)
}

@Test func dragOffersOneRenderedPNGAsBothImageAndTemporaryFile() throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let image = try #require(
    NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 15, pixelsHigh: 12,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
  let provider = DragProvider(image: try #require(image.cgImage), name: "Área 1", directory: root)
  let item = provider.item()
  let data = try #require(item.data(forType: .png))
  #expect(provider.file == nil)
  let fileURL = item.string(forType: .fileURL)
  let drag = try #require(provider.file)
  #expect(fileURL == drag.url.absoluteString)
  #expect(drag.url.lastPathComponent == "Área 1.png")
  #expect(try Data(contentsOf: drag.url) == data)
  let other = try DraggedPNG(data, name: "Área 1", directory: root)
  drag.remove()
  #expect(!FileManager.default.fileExists(atPath: drag.url.path))
  DraggedPNG.clean(directory: root)
  #expect(FileManager.default.fileExists(atPath: other.url.path))
  DraggedPNG.clean(directory: root, now: Date().addingTimeInterval(601))
  #expect(!FileManager.default.fileExists(atPath: other.url.path))
}

@Test(arguments: [0.75, 1.0, 1.5])
func previewSwipesSeparateDismissalFromTransfers(scale: Double) {
  let size = PreviewStack(scale: scale, right: false, overlap: 20).size
  for delta in [CGPoint(x: 3, y: 1), CGPoint(x: 40, y: 38), CGPoint(x: -60, y: -60)] {
    #expect(PreviewGesture.direction(delta) == .pending)
  }
  #expect(PreviewGesture.direction(CGPoint(x: 44, y: -21)) == .export)
  #expect(PreviewGesture.direction(CGPoint(x: -18, y: 45)) == .hide)
  #expect(PreviewGesture.direction(CGPoint(x: -18, y: -45)) == .tuck)
  #expect(PreviewGesture.dismiss.distance(in: size) > PreviewGesture.tuck.distance(in: size))
  for action in [PreviewGesture.dismiss, .tuck, .hide] {
    let reach = action.distance(in: size)
    let unit = action == .dismiss ? CGPoint(x: -1, y: 0) : CGPoint(x: 0, y: action == .hide ? 1 : -1)
    func vector(_ length: CGFloat) -> CGPoint { CGPoint(x: unit.x * length, y: unit.y * length) }
    #expect(!action.commits(vector(reach - 1), in: size))
    #expect(action.commits(vector(reach + 1), in: size))
    #expect(!action.commits(vector(-reach), in: size))
    #expect(action.progress(vector(reach * 2), in: size) == 1)
    #expect(action.progress(vector(-reach), in: size) == 0)
  }
  #expect(!PreviewGesture.dismiss.commits(CGPoint(x: -90, y: 100), in: size))
}

@Test func previewDragUsesSourceBoundsAndPreservesAspectRatio() {
  let box = CGRect(x: 0, y: 0, width: 210, height: 150)
  #expect(
    PreviewGesture.dragFrame(image: CGSize(width: 800, height: 480), in: box)
      == CGRect(x: 0, y: 12, width: 210, height: 126))
  #expect(
    PreviewGesture.dragFrame(image: CGSize(width: 480, height: 800), in: box)
      == CGRect(x: 42, y: -30, width: 126, height: 210))
  #expect(
    PreviewGesture.dragFrame(image: CGSize(width: 60, height: 40), in: box)
      == CGRect(x: 75, y: 55, width: 60, height: 40))
}

@Test func motionNeverOvershootsOrIgnoresReduceMotion() {
  for motion in PreviewMotion.allCases {
    #expect(motion.duration(reduced: true) == 0)
    #expect(motion.duration(reduced: false) > 0)
    #expect(motion.progress(at: 0) == 0)
    #expect(motion.progress(at: 1) == 1)
    let frames = (0...60).map { motion.progress(at: CGFloat($0) / 60) }
    #expect(frames == frames.sorted())
  }
  #expect(PreviewMotion.opacity(progress: 0) == 1)
  #expect(PreviewMotion.opacity(progress: 0.5) > PreviewMotion.opacity(progress: 1))
  #expect(PreviewMotion.opacity(progress: 1) > 0.5)
}

@Test(arguments: [false, true])
func trackpadRejectsJitterAndConsumesEachStrokeOnce(inverted: Bool) {
  let sign: CGFloat = inverted ? 1 : -1
  let size = PreviewStack(scale: 1, right: false, overlap: 0).size
  var stroke = PreviewScroll()
  func push(_ x: CGFloat, _ y: CGFloat, tucked: Bool = false) -> PreviewScroll.Action? {
    stroke.push(CGPoint(x: x * sign, y: -y * sign), inverted: inverted, tucked: tucked, size: size)
  }
  #expect(push(-1, 2) == nil)
  #expect(push(1, -2) == nil)
  #expect(push(-40, 39) == nil)
  #expect(push(39, -39) == nil)
  #expect(push(-1, 24) == nil)
  #expect(push(1, 35) == .hide)
  #expect(push(-150, 0) == nil)
  stroke = PreviewScroll()
  #expect(push(-90, 8) == .dismiss)
  stroke = PreviewScroll()
  #expect(push(-3, -90) == .tuck)
  stroke = PreviewScroll()
  #expect(push(0, 30, tucked: true) == .restore)
  stroke = PreviewScroll()
  #expect(push(-150, 0, tucked: true) == nil)
}

@Test func captureControlsWrapBeforeTheyClip() {
  let minimum = CaptureToolbarLayout.fullWidth + 24
  #expect(CaptureToolbarLayout.stacks(in: minimum - 1))
  #expect(!CaptureToolbarLayout.stacks(in: minimum))
  #expect(CaptureToolbarLayout.actions + 12 <= 400)
}

@Test func unknownCaptureOriginsFitThePointerDisplayWithoutUpscaling() {
  let screen = CGRect(x: -1440, y: 100, width: 1440, height: 900)
  #expect(PreviewTransition.fittedSource(size: CGSize(width: 2880, height: 1800), screen: screen) == screen)
  #expect(
    PreviewTransition.fittedSource(size: CGSize(width: 600, height: 5400), screen: screen)
      == CGRect(x: -770, y: 100, width: 100, height: 900))
  #expect(
    PreviewTransition.fittedSource(size: CGSize(width: 400, height: 200), screen: screen)
      == CGRect(x: -920, y: 450, width: 400, height: 200))
}

@Test func cutoutKeepsItsAspectAndLandsInsideTheCard() {
  let rect = CGRect(x: -1260, y: -110, width: 640, height: 360)
  let capture = PreviewTransition.screenRect(rect, primaryTop: 900)
  #expect(capture == CGRect(x: -1260, y: 650, width: 640, height: 360))
  let destination = CGRect(x: -1400, y: 100, width: 216, height: 136)
  for size in [
    CGSize(width: 640, height: 360), CGSize(width: 120, height: 600), CGSize(width: 6, height: 4),
  ] {
    let source = CGRect(origin: capture.origin, size: size)
    let transition = PreviewTransition(source: source, destination: destination)
    let opening = PreviewTransition(source: destination, destination: source, expanding: true)
    #expect(transition.frame(at: 0) == source)
    #expect(transition.frame(at: 1) == destination)
    for scale: CGFloat in [1, 2] {
      let pixels = CGSize(width: size.width * scale, height: size.height * scale)
      for index in 0...24 {
        let t = CGFloat(index) / 24
        let card = transition.frame(at: t)
        let image = transition.imageFrame(at: t, pixels: pixels)
        let reversed = opening.imageFrame(at: 1 - t, pixels: pixels)
        #expect(abs(reversed.minX - image.minX) < 0.0001)
        #expect(abs(reversed.minY - image.minY) < 0.0001)
        #expect(abs(reversed.maxX - image.maxX) < 0.0001)
        #expect(abs(reversed.maxY - image.maxY) < 0.0001)
        #expect(card.insetBy(dx: -0.01, dy: -0.01).contains(image))
        #expect(abs(image.width / image.height - size.width / size.height) < 0.0001)
        #expect(abs(image.midX - card.midX) < 0.0001)
        #expect(abs(image.midY - card.midY) < 0.0001)
        if index == 24 { #expect(destination.insetBy(dx: 3.99, dy: 3.99).contains(image)) }
      }
    }
  }
}
