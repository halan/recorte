import AppKit
import Capture
import Testing

@testable import RecorteApp

@Test func hoverReadingMovesAboveTheCardWhenTheGapLabelIsBelow() {
  let bounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
  let cursor = CGPoint(x: 405, y: 621)
  let size = CGSize(width: 194, height: 23)
  let gap = CGRect(x: 485, y: 595, width: 82, height: 20)
  var placement = RulerHoverPlacement()
  let normal = placement.frame(at: cursor, size: size, in: bounds, avoiding: [])
  #expect(normal.intersects(gap))
  let clear = placement.frame(at: cursor, size: size, in: bounds, avoiding: [gap])
  #expect(clear.minY > cursor.y && !clear.intersects(gap))
  for x: CGFloat in [0, bounds.maxX] {
    for y: CGFloat in [0, bounds.maxY] {
      let point = CGPoint(x: x, y: y)
      let frame = placement.frame(at: point, size: size, in: bounds, avoiding: [gap])
      #expect(bounds.contains(frame) && !frame.contains(point))
    }
  }
}

@Test func rulerLabelKeepsItsQuadrantAcrossSmallMovements() {
  var placement = RulerHoverPlacement()
  let bounds = CGRect(x: 0, y: 0, width: 500, height: 400)
  func frame(_ x: CGFloat, _ y: CGFloat) -> CGRect {
    placement.frame(
      at: CGPoint(x: x, y: y), size: CGSize(width: 100, height: 24), in: bounds, avoiding: [])
  }
  #expect(frame(310, 110).origin == CGPoint(x: 321, y: 75))
  #expect(frame(330, 90).origin == CGPoint(x: 341, y: 55))
  #expect(frame(331, 89).origin == CGPoint(x: 219, y: 99))
}

@MainActor @Test func heldLabelsUseFittedWidthAndStayHorizontal() {
  let small = RulerLabel("24 px · 12 pt", compact: true)
  #expect(small.size.height == 17)
  #expect(RulerLabel("400 × 240 px").size.height == 24)
  let w = small.size.width
  #expect(small.distanceCenter(in: CGRect(x: 0, y: 60, width: w + 9, height: 0)).y == 41.5)
  #expect(small.distanceCenter(in: CGRect(x: 0, y: 60, width: w + 10, height: 0)).y == 60)
  #expect(small.distanceCenter(in: CGRect(x: 0, y: 60, width: 0, height: 26)).x == w / 2 + 10)
  #expect(small.distanceCenter(in: CGRect(x: 0, y: 60, width: 0, height: 27)).x == 0)
}

@MainActor @Test func rulerKeyboardUsesPointsEvenOnRetina() {
  func move(_ key: UInt16, large: Bool = false) -> CGPoint? {
    RegionView.nudged(
      CGPoint(x: 5, y: 10), key: key, large: large, in: CGRect(x: 0, y: 0, width: 12, height: 30),
      scale: 2)
  }
  #expect(move(123)?.x == 4)
  #expect(move(124)?.x == 6)
  #expect(move(125)?.y == 9)
  #expect(move(126, large: true)?.y == 20)
  #expect(move(124, large: true)?.x == 11.5)
  #expect(move(123, large: true)?.x == 0)
  #expect(move(49) == nil)
}

@MainActor @Test func heldGapsRemainBelowTheirLinesNextToRetinaCardLabels() throws {
  let canvas = NSImage(size: CGSize(width: 1512, height: 982))
  canvas.lockFocus()
  defer { canvas.unlockFocus() }
  var board = RulerBoard()
  for x in [320, 752] { board.add(.object(CGRect(x: x, y: 552, width: 200, height: 120))) }
  for (x, width) in [(520, 12), (732, 20), (952, 4)] {
    board.add(.distance(CGRect(x: x, y: 625, width: width, height: 0)))
  }
  let captions = RulerRendering(
    board: board, scale: 2, bounds: CGRect(origin: .zero, size: canvas.size)
  ).draw()
  try #require(captions.count == 5)
  for (index, frame) in captions.enumerated() {
    if index >= 2 { #expect(frame.maxY < 625) }
    #expect(!captions.prefix(index).contains(where: { $0.intersects(frame) }))
  }
}
