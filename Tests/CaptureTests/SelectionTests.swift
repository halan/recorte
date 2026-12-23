import Capture
import CoreGraphics
import Foundation
import Testing

private let screen = CGRect(x: 0, y: 0, width: 800, height: 600)
private let area = CGRect(x: 50, y: 40, width: 200, height: 100)

@Test func moveClampsWithoutShrinking() {
  let result = placeSelection(area.offsetBy(dx: -80, dy: 900), in: screen)
  #expect(result == CGRect(x: 0, y: 500, width: 200, height: 100))
  #expect(placeSelection(screen, in: area).isEmpty)
}

@Test func handlesRespectBounds() {
  for grip in SelectionGrip.allCases {
    for offset in [-1000, 1000] {
      let r = grip.resize(area, by: CGPoint(x: offset, y: offset), in: screen)
      #expect(screen.contains(r))
      #expect(r.width >= 3 && r.height >= 3)
    }
  }
}

@Test func handlesKeepOppositeEdge() {
  let delta = CGPoint(x: 12, y: -5)
  #expect(
    SelectionGrip.topLeft.resize(area, by: delta, in: screen)
      == CGRect(x: 62, y: 40, width: 188, height: 95))
  #expect(
    SelectionGrip.right.resize(area, by: delta, in: screen)
      == CGRect(x: 50, y: 40, width: 212, height: 100))
}

@Test func contextualToolbarPosition() {
  let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
  let size = CGSize(width: 688, height: 54)
  let bar = captureBarFrame(
    for: CGRect(x: 250, y: 200, width: 640, height: 360),
    size: size, in: display)
  #expect(bar == CGRect(x: 226, y: 109, width: 688, height: 54))
  let flipped = captureBarFrame(
    for: CGRect(x: 1, y: 2, width: 90, height: 120),
    size: size, in: display)
  #expect(display.contains(flipped) && flipped.minY > 122)
}

@Test func ratioKeepsOppositeCorner() {
  let r = SelectionGrip.topRight.constrainedResize(
    area, by: CGPoint(x: 120, y: 80),
    ratio: 16 / 9, in: screen)
  #expect(r == CGRect(x: 50, y: 40, width: 320, height: 180))
}

@Test func retinaSnapAndMargins() throws {
  let ctx = try #require(
    CGContext(
      data: nil, width: 200, height: 120, bitsPerComponent: 8,
      bytesPerRow: 800, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.setFillColor(gray: 1, alpha: 1)
  ctx.fill(CGRect(x: 40, y: 30, width: 110, height: 50))
  let image = try #require(ctx.makeImage())
  let edges = try #require(EdgeMap(image, width: 100))
  #expect(edges.span(CGPoint(x: 30, y: 25)) == CGRect(x: 20, y: 15, width: 55, height: 25))
  #expect(edges.snap(CGPoint(x: 24, y: 36)) == CGPoint(x: 20, y: 40))
  #expect(edges.snap(CGPoint(x: 30, y: 25)) == CGPoint(x: 30, y: 25))
  #expect(edges.span(CGPoint(x: 10, y: 25)).width == 20)
}
