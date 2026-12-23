import AppKit
import Testing
@testable import RecorteApp

@Test func edgeDropZonesStayConstantOnScreen() {
  let size = CGSize(width: 500, height: 400)
  for zoom: CGFloat in [0.5, 1, 2] {
    let d = 20 / zoom
    #expect(ScreenshotPlacement.nearest(CGPoint(x: d, y: 200), size: size, zoom: zoom) == .left)
    #expect(ScreenshotPlacement.nearest(CGPoint(x: 500 - d, y: 200), size: size, zoom: zoom) == .right)
    #expect(ScreenshotPlacement.nearest(CGPoint(x: 250, y: d), size: size, zoom: zoom) == .below)
    #expect(ScreenshotPlacement.nearest(CGPoint(x: 250, y: 400 - d), size: size, zoom: zoom) == .above)
    #expect(ScreenshotPlacement.nearest(CGPoint(x: 24 / zoom, y: 200), size: size, zoom: zoom) == .overlay)
  }
}

@Test func imageCornerScalingPreservesProportionsAndAnchor() {
  let box = CGRect(x: 50, y: 40, width: 120, height: 80)
  for corner in ImageCorner.allCases {
    let delta = CGPoint(x: corner.right ? 60 : -60, y: corner.top ? 40 : -40)
    for scale: CGFloat in [1, 2] {
      let grown = corner.resize(box, by: delta, scale: scale, limit: nil)
      #expect(grown.size == CGSize(width: 180, height: 120))
      #expect(corner.right ? grown.minX == box.minX : grown.maxX == box.maxX)
      #expect(corner.top ? grown.minY == box.minY : grown.maxY == box.maxY)
      let limit = CGSize(width: 200, height: 140)
      let locked = corner.resize(box, by: delta, scale: scale, limit: limit)
      #expect(CGRect(origin: .zero, size: limit).contains(locked))
      #expect(abs(locked.width - 1.5 * locked.height) <= 1 / scale)
      let crossed = corner.resize(
        box, by: CGPoint(x: -delta.x * 5, y: -delta.y * 5),
        scale: scale, limit: nil)
      #expect(crossed.width == 12 && crossed.height == 8)
    }
  }
}

@Test func incomingImageUsesNaturalSizeUntilItNeedsToFit() {
  let base = CGSize(width: 100, height: 200)
  for scale: CGFloat in [1, 2] {
    let layout = ScreenshotPlacement.overlay.layout(
      base: base, addition: CGSize(width: 90, height: 185),
      scale: scale, center: CGPoint(x: 10, y: 230))
    #expect(layout.extra == CGRect(x: 0, y: 15, width: 90, height: 185))
    let large = ScreenshotPlacement.overlay.layout(
      base: base, addition: CGSize(width: 250, height: 125),
      scale: scale, center: .zero)
    #expect(large.extra == CGRect(x: 0, y: 0, width: 100, height: 50))
    for side in ScreenshotPlacement.allCases where side != .overlay {
      let attached = side.layout(
        base: base, addition: CGSize(width: 133, height: 75),
        scale: scale, center: .zero)
      #expect(!attached.extra.intersects(attached.original))
      #expect(attached.extra.size == CGSize(width: 133, height: 75))
      for value in [attached.extra.minX, attached.extra.minY, attached.original.minX, attached.original.minY]
      {
        #expect((value * scale).rounded() == value * scale)
      }
    }
  }
}

@Test @MainActor func cancelledImageSelectionSkipsDecodingAndCorruptFilesFail() throws {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
  defer { try? FileManager.default.removeItem(at: url) }
  #expect(try Editor.pickedImage(.cancel, url: url) == nil)
  try Data("invalid image".utf8).write(to: url)
  #expect(throws: (any Error).self) { try Editor.pickedImage(.OK, url: url) }
}
