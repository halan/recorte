import Capture
import CoreGraphics
import Testing

private func chart(scale: CGFloat, tolerance: RulerTolerance = .medium) throws -> EdgeMap {
  let width = Int(1512 * scale)
  let height = Int(982 * scale)
  let context = try #require(
    CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  context.scaleBy(x: scale, y: scale)
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 1512, height: 982))
  for x in [320, 532, 752, 956] {
    for y in [552, 420, 280] {
      let opacity: CGFloat = y == 280 ? (x == 320 ? 0.025 : 0.1) : 1
      context.setFillColor(red: 0.1, green: 0.6, blue: 0.67, alpha: opacity)
      context.fill(CGRect(x: x, y: y, width: 200, height: 120))
    }
  }
  let image = try #require(context.makeImage())
  return try #require(EdgeMap(image, width: 1512, rulerTolerance: tolerance))
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func rulerChartMeasuresCardsGapsAndScreenMargins(scale: CGFloat) throws {
  let map = try chart(scale: scale)
  let board = RulerBoard()
  func reading(_ x: CGFloat, _ y: CGFloat) -> GapMeasurement? {
    map.rulerReading(at: CGPoint(x: x, y: y), board: board)
  }
  for (x, gap) in [(526, 12), (742, 20), (954, 4)] {
    #expect(reading(CGFloat(x), 625)?.horizontal?.length == gap * Int(scale))
  }
  #expect(reading(422, 546)?.vertical?.length == 12 * Int(scale))
  #expect(reading(620, 410)?.vertical?.length == 20 * Int(scale))
  #expect(reading(405, 622)?.horizontal?.length == 200 * Int(scale))
  #expect(reading(405, 622)?.vertical?.length == 120 * Int(scale))
  #expect(reading(100, 622)?.horizontal?.length == 320 * Int(scale))
  #expect(map.measurement(at: CGPoint(x: 100, y: 622)) == nil)
  let fit = map.preview(
    from: CGPoint(x: 314.5, y: 677), to: CGPoint(x: 525, y: 547), intent: .measure)
  #expect(fit.box == CGRect(x: 320, y: 552, width: 200, height: 120))
}

@Test func faintCardBecomesMeasurableWithoutChangingTheOtherGap() throws {
  let normal = try chart(scale: 2)
  let sensitive = try chart(scale: 2, tolerance: .zero)
  let position = CGPoint(x: 372, y: 410)
  let board = RulerBoard()
  #expect(normal.rulerReading(at: position, board: board)?.vertical?.lower == 0)
  #expect(sensitive.rulerReading(at: position, board: board)?.vertical?.length == 40)
  #expect(normal.rulerReading(at: CGPoint(x: 620, y: 410), board: board)?.vertical?.length == 40)
}

@Test func onlyCrossingGuidesAndObjectEdgesLimitTheLiveRuler() throws {
  let map = try chart(scale: 2)
  var board = RulerBoard()
  let point = CGPoint(x: 100, y: 622)
  board.add(.guide(horizontal: false, position: 80.5))
  board.add(.guide(horizontal: true, position: 630))
  board.add(.object(CGRect(x: 125, y: 600, width: 24, height: 32)))
  board.add(.object(CGRect(x: 110, y: 200, width: 24, height: 32)))
  board.add(.distance(CGRect(x: 105, y: 612, width: 0, height: 30)))
  let live = map.rulerReading(at: point, board: board)
  #expect(live?.horizontal == PixelGap(161, 250))
  #expect(
    map.rulerReading(at: point, board: board, snapToGuides: false)?.horizontal == PixelGap(0, 250))
  #expect(
    map.rulerReading(at: point, board: board, snapToAreas: false)?.horizontal == PixelGap(161, 640))
  #expect(
    map.rulerReading(at: point, board: board, snapToGuides: false, snapToAreas: false)?.horizontal
      == PixelGap(0, 640))
  #expect(live?.vertical == PixelGap(0, 1260))
  #expect(map.measurement(at: point) == nil)
  board.clear()
  #expect(map.rulerReading(at: point, board: board)?.horizontal == PixelGap(0, 640))
}

@Test(arguments: [1, 2])
func rulerContrastChartMatchesAllFourProfiles(scale: Int) throws {
  let context = try #require(
    CGContext(
      data: nil, width: 1512 * scale, height: 982 * scale, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 1512, height: 982))
  let deltas = [1, 7, 8, 13, 14, 26, 27, 6]
  for (i, d) in deltas.enumerated() {
    let x = CGFloat(80 + i * 170)
    context.setFillColor(gray: 0, alpha: 1)
    context.fill([
      CGRect(x: x, y: 622, width: 120, height: 90), CGRect(x: x, y: 382, width: 120, height: 90),
    ])
    // The last sample changes all three channels by six. Summing them would
    // incorrectly shorten the reading at low and medium tolerance.
    let c = CGFloat(255 - d) / 255
    context.setFillColor(red: c, green: i == 7 ? c : 1, blue: i == 7 ? c : 1, alpha: 1)
    context.fill(CGRect(x: x, y: 512, width: 120, height: 90))
  }
  let image = try #require(context.makeImage())
  let expected = [
    [20, 20, 20, 20, 20, 20, 20, 20], [150, 150, 20, 20, 20, 20, 20, 150],
    [150, 150, 150, 150, 20, 20, 20, 150], [150, 150, 150, 150, 150, 150, 20, 150],
  ]
  for (index, profile) in RulerTolerance.allCases.enumerated() {
    let map = try #require(EdgeMap(image, width: 1512, rulerTolerance: profile))
    let row = deltas.indices.map { i in
      map.rulerReading(at: CGPoint(x: 140 + 170 * i, y: 612), board: RulerBoard())?.vertical?.length
        ?? -1
    }
    #expect(row == expected[index].map { $0 * scale })
  }
}

@Test func rulerProfileKeysClampAndCycle() {
  #expect(RulerTolerance.medium.stepped(by: 1) == .high)
  #expect(RulerTolerance.high.stepped(by: 1) == .high)
  #expect(RulerTolerance.high.stepped(by: 1, wrapping: true) == .zero)
  #expect(RulerTolerance.zero.stepped(by: -1) == .zero)
}

@Test func rulerSamplesOnlyThePointerRowWhileCropIgnoresIsolatedNoise() throws {
  let context = try #require(
    CGContext(
      data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
  context.setFillColor(gray: 0, alpha: 1)
  context.fill(CGRect(x: 30, y: 32, width: 1, height: 1))
  let image = try #require(context.makeImage())
  let ruler = try #require(EdgeMap(image, width: 64, rulerTolerance: .medium))
  let crop = try #require(EdgeMap(image, width: 64))
  let cursor = CGPoint(x: 26, y: 32)
  #expect(ruler.rulerReading(at: cursor, board: RulerBoard())?.horizontal?.upper == 30)
  #expect(
    ruler.rulerReading(at: CGPoint(x: 26, y: 33), board: RulerBoard())?.horizontal?.upper == 64)
  #expect(crop.snap(cursor) == cursor)
}
