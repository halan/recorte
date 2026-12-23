import Capture
import CoreGraphics
import Testing

/// An O and a Y with known ink bounds. The Y starts five points farther
/// into the gap than its stem. Rows above and below have closer neighbors.
private func glyphMap(
  _ scale: Int, dark: Bool, rotate: Bool = false, ruler: Bool = true, useLetterBounds: Bool = true
) throws
  -> EdgeMap
{
  let size = 120 * scale
  let context = try #require(
    CGContext(
      data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
  if rotate {
    context.translateBy(x: 120, y: 0)
    context.rotate(by: .pi / 2)
  }
  context.setShouldAntialias(false)
  context.setFillColor(gray: dark ? 0 : 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
  context.setFillColor(gray: dark ? 1 : 0, alpha: 1)
  for y in [29, 69] {
    context.fill(CGRect(x: 18, y: y, width: 28, height: 12))
    context.fill(CGRect(x: 70, y: y, width: 26, height: 12))
  }
  context.fillEllipse(in: CGRect(x: 16, y: 44, width: 16, height: 16))
  context.setFillColor(gray: dark ? 0 : 1, alpha: 1)
  context.fillEllipse(in: CGRect(x: 19, y: 47, width: 10, height: 10))
  context.setFillColor(gray: dark ? 1 : 0, alpha: 1)
  context.fill(CGRect(x: 85, y: 44, width: 2, height: 9))
  for i in 0..<6 {
    context.fill(CGRect(x: 85 - i, y: 53 + i, width: 2, height: 1))
    context.fill(CGRect(x: 85 + i, y: 53 + i, width: 2, height: 1))
  }
  let image = try #require(context.makeImage())
  return try #require(
    EdgeMap(
      image, width: 120, rulerTolerance: ruler ? .medium : nil, useLetterBounds: useLetterBounds))
}

@Test(arguments: [1, 2], [true, false])
func rulerMeasuresTheInkEnvelopeOnBothAxes(scale: Int, dark: Bool) throws {
  for rotate in [false, true] {
    let map = try glyphMap(scale, dark: dark, rotate: rotate)
    let expected = PixelGap(32 * scale, 80 * scale)
    for i in 45...58 {
      let point = rotate ? CGPoint(x: 120 - i, y: 55) : CGPoint(x: 55, y: i)
      let live = try #require(map.rulerReading(at: point, board: RulerBoard()))
      #expect((rotate ? live.vertical : live.horizontal) == expected)
      let mark = try #require(map.rulerMark(at: point))
      #expect(mark == RulerMark.held(live, horizontal: !rotate, at: point, scale: CGFloat(scale)))
    }
  }
}

@Test(arguments: [1, 2])
func glyphSnapProtectsCountersAndHonorsNearerGuides(scale: Int) throws {
  let map = try glyphMap(scale, dark: false)
  let hole = try #require(map.rulerReading(at: CGPoint(x: 24, y: 52), board: RulerBoard()))
  #expect(hole.horizontal == PixelGap(19 * scale, 29 * scale))
  #expect(map.snap(CGPoint(x: 76, y: 46)).x == 80)
  #expect(map.snap(CGPoint(x: 72, y: 46)).x == 72)
  var board = RulerBoard()
  board.add(.guide(horizontal: false, position: 63))
  let live = map.rulerReading(at: CGPoint(x: 55, y: 46), board: board)
  #expect(live?.horizontal == PixelGap(32 * scale, 63 * scale))
  let crop = try glyphMap(scale, dark: false, ruler: false)
  #expect(crop.snap(CGPoint(x: 76, y: 46)).x == 76)
}

@Test func rulerDoesNotExpandFlatShapesOrDistantRows() throws {
  let map = try glyphMap(2, dark: true)
  #expect(
    map.rulerReading(at: CGPoint(x: 55, y: 34), board: RulerBoard())?.horizontal
      == PixelGap(92, 140))
  #expect(
    map.rulerReading(at: CGPoint(x: 55, y: 65), board: RulerBoard())?.horizontal == PixelGap(0, 240)
  )
}

@Test(arguments: [1, 2], [true, false])
func contourModeFollowsTheActualStroke(scale: Int, dark: Bool) throws {
  for rotate in [false, true] {
    let map = try glyphMap(scale, dark: dark, rotate: rotate, useLetterBounds: false)
    let point = rotate ? CGPoint(x: 69, y: 55) : CGPoint(x: 55, y: 51)
    let live = try #require(map.rulerReading(at: point, board: RulerBoard()))
    #expect((rotate ? live.vertical : live.horizontal) == PixelGap(32 * scale, 85 * scale))
    #expect(
      map.rulerMark(at: point)
        == RulerMark.held(live, horizontal: !rotate, at: point, scale: CGFloat(scale)))
    let nearStem = rotate ? CGPoint(x: 69, y: 79) : CGPoint(x: 79, y: 51)
    let snapped = map.snap(nearStem)
    #expect((rotate ? snapped.y : snapped.x) == 85)
  }
}
