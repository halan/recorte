import CoreGraphics
import ImageEditing
import Testing

@Test func curvedArrowFollowsItsHandleAndKeepsBendWhenResized() {
  var arrow = ArrowShape(
    tail: CGPoint(x: 88, y: 344), tip: CGPoint(x: 528, y: 344), style: .openArrow, width: 6)
  #expect(arrow.point(.bend) == CGPoint(x: 308, y: 344))
  arrow.move(.bend, to: CGPoint(x: 235, y: 435))
  #expect(arrow.contains(CGPoint(x: 235, y: 435), tolerance: 2))
  #expect(!arrow.contains(CGPoint(x: 308, y: 344), tolerance: 2))
  arrow.move(.tip, to: CGPoint(x: 728, y: 324))
  #expect(arrow.point(.bend) == CGPoint(x: 335, y: 425))
  #expect(arrow.contains(CGPoint(x: 335, y: 425), tolerance: 1))
  #expect(!arrow.contains(CGPoint(x: 335, y: 346), tolerance: 1))
  arrow.doubleEnded = true
  #expect(arrow.grips.count == 3)
  #expect(arrow.contains(arrow.tail, tolerance: 1))
  #expect(arrow.contains(arrow.tip, tolerance: 1))
}

@Test(arguments: [AnnotationStyle.standard, .solidArrow, .openArrow])
func arrowShapesHaveFiniteBoundsAndSupportShortDrags(style: AnnotationStyle) {
  var arrow = ArrowShape(tail: .zero, tip: .zero, style: style, width: 6)
  #expect(arrow.outline.isEmpty)
  arrow.move(.tip, to: CGPoint(x: 2, y: 0))
  #expect(arrow.outline.boundingBoxOfPath.height < 4)
  arrow.move(.tip, to: CGPoint(x: 440, y: 0))
  #expect(arrow.contains(CGPoint(x: 220, y: 0), tolerance: 1))
  #expect(!arrow.contains(CGPoint(x: 220, y: 60), tolerance: 4))
  #expect(arrow.grips.count == 3)
  arrow.doubleEnded = true
  arrow.move(.bend, to: CGPoint(x: 220, y: 50))
  #expect(arrow.contains(CGPoint(x: 220, y: 50), tolerance: 1))
  #expect(!arrow.contains(CGPoint(x: 220, y: 0), tolerance: 1))
  #expect(arrow.contains(arrow.tail, tolerance: 1))
  #expect(arrow.contains(arrow.tip, tolerance: 1))
  arrow.move(.tail, to: CGPoint(x: 30, y: 10), constrained: true)
  #expect(abs(arrow.tail.y) < 0.001)
}

@Test func objectAlignmentIsStableAcrossZoomAndReleasesWithoutDrift() {
  for zoom: CGFloat in [0.5, 1, 2] {
    var snap = ObjectAlignment()
    let targets = [CGRect(x: 0, y: 0, width: 500, height: 300), CGRect(x: 120, y: 80, width: 40, height: 60)]
    func drag(_ distance: CGFloat) -> CGPoint {
      snap.align(
        CGRect(x: 120 + distance / zoom, y: 5 / zoom, width: 40, height: 40),
        to: targets, zoom: zoom)
    }
    #expect(drag(5) == CGPoint(x: -5 / zoom, y: -5 / zoom))
    #expect(drag(8).x == -8 / zoom)
    #expect(drag(10).x == 0)
    #expect(drag(8).x == 0)
  }
}

@Test func asymmetricCurveKeepsBothFilledArrowheadsTheSameSize() {
  let arrow = ArrowShape(
    tail: .zero, tip: CGPoint(x: 440, y: 0), bend: CGPoint(x: -75, y: 90),
    style: .solidArrow, width: 6, doubleEnded: true)
  var points: [CGPoint] = []
  arrow.outline.applyWithBlock { element in
    if element.pointee.type == .addLineToPoint { points.append(element.pointee.points[0]) }
  }
  func wingLength(_ endpoint: CGPoint) -> CGFloat {
    guard let i = points.firstIndex(of: endpoint), i > 0 else { return 0 }
    return hypot(points[i - 1].x - endpoint.x, points[i - 1].y - endpoint.y)
  }
  #expect(wingLength(arrow.tail) > 42)
  #expect(abs(wingLength(arrow.tail) - wingLength(arrow.tip)) < 0.01)
}
