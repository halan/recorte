import CoreGraphics
import Testing

@testable import Capture

@Test func guideMovementAndUndoKeepTheOtherMeasurements() {
  var board = RulerBoard()
  let object = RulerMark.object(CGRect(x: 50, y: 100, width: 130, height: 50))
  board.add(object)
  board.add(object)
  board.toggleGuide(horizontal: true, position: 120)
  board.toggleGuide(horizontal: true, position: 100.5)
  board.toggleGuide(horizontal: false, position: 45)
  #expect(board.marks.count == 4)
  #expect(board.guides(horizontal: true, in: 0...110) == [100.5])
  let guide = RulerMark.guide(horizontal: true, position: 100.5)
  #expect(board.nearestGuide(at: CGPoint(x: 51, y: 102)) == guide)
  board.move(guide, to: 110)
  #expect(board.guides(horizontal: true, in: 0...200) == [110, 120])
  board.undo()
  #expect(board.guides(horizontal: true, in: 0...200) == [100.5, 120])
  board.toggleGuide(horizontal: true, position: 120)
  board.clear()
  #expect(board.marks.isEmpty)
  board.undo()
  #expect(board.marks == [object, guide, .guide(horizontal: false, position: 45)])
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func heldDistancesConvertPixelsToPointsOnlyOnce(scale: CGFloat) {
  let gap = GapMeasurement(horizontal: PixelGap(9, 33), vertical: PixelGap(12, 52))
  let p = CGPoint(x: 10, y: 22)
  #expect(
    RulerMark.held(gap, horizontal: true, at: p, scale: scale)
      == .distance(CGRect(x: 9 / scale, y: 22, width: 24 / scale, height: 0)))
  #expect(
    RulerMark.held(gap, horizontal: false, at: p, scale: scale)
      == .distance(CGRect(x: 10, y: 12 / scale, width: 0, height: 40 / scale)))
}

@Test func paddingNeverShrinksOrClipsAtAnyScreenCorner() {
  var board = RulerBoard()
  for x in [7, 72] {
    for y in [7, 72] {
      board.add(.object(CGRect(x: x, y: y, width: 21, height: 21)))
    }
  }
  let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
  #expect(board.captureRects(at: nil, all: true, padding: 8, in: bounds) == board.objects)
  #expect(
    board.captureRects(at: nil, all: true, padding: 7, in: bounds)
      == board.objects.map { $0.insetBy(dx: -7, dy: -7) })
}
