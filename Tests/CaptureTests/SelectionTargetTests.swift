import Capture
import CoreGraphics
import Testing

struct SelectionTargetTests {
  let display = CGRect(x: 0, y: 0, width: 960, height: 640)
  let pane = CGRect(x: 190, y: 55, width: 750, height: 505)
  let body = CGRect(x: 220, y: -940, width: 680, height: 1280)
  let line = CGRect(x: 240.5, y: 300, width: 185, height: 20)
  let point = CGPoint(x: 279, y: 308)

  @Test func nestedMessageClipsToViewportAndSkipsSiblings() {
    let previous = CGRect(x: 220, y: 380, width: 680, height: 180)
    let chain = SelectionTargets.visibleAncestors([line, body, pane], in: display)
    var targets = SelectionTargets()
    targets.update(
      at: point, in: display, candidates: [previous, display, line, .null] + chain, scale: 2)
    #expect(targets.current == line)
    targets.step(outward: true)
    #expect(targets.current == CGRect(x: 220, y: 55, width: 680, height: 285))
    targets.update(at: CGPoint(x: 280, y: 307), in: display, candidates: chain, scale: 2)
    #expect(targets.current == body.intersection(pane))
    targets.step(outward: true)
    targets.step(outward: true)
    #expect(targets.current == pane)
    targets.step(outward: false)
    targets.step(outward: false)
    #expect(targets.current == line)
    targets.update(at: CGPoint(x: 300, y: 410), in: display, candidates: [previous])
    #expect(targets.current == previous)
    targets.update(at: .zero, in: display, candidates: [])
    #expect(targets.current == nil)
  }

  @Test func lateAccessibilityReplyKeepsKeyboardChoice() {
    var path = SelectionTargets()
    let group = line.insetBy(dx: -12, dy: -24)
    path.update(at: point, in: display, candidates: [line, group])
    path.step(outward: true)
    let chosen = path.current
    path.update(at: point, in: display, candidates: [], containers: [pane])
    #expect(path.current == chosen)
    path.update(at: CGPoint(x: 400, y: 402), in: display, candidates: [], containers: [pane])
    #expect(path.current == pane)
  }

  @Test func crossingOCRDoesNotHideAClippedContainer() {
    let crossing = CGRect(x: 207, y: 298, width: 380, height: 23)
    var paths = SelectionTargets()
    paths.update(at: point, in: display, candidates: [crossing], containers: [body, pane])
    #expect(paths.current == body.intersection(pane))
    paths.step(outward: true)
    #expect(paths.current == pane)
  }

  @Test(arguments: [CGFloat(1), CGFloat(2)])
  func alignToScreenPixels(_ scale: CGFloat) {
    var path = SelectionTargets()
    let fractional = CGRect(x: 240.69, y: 300.75, width: 185.3, height: 19.33)
    path.update(at: point, in: display, candidates: [fractional], scale: scale)
    let expected =
      scale == 2
      ? CGRect(x: 240.5, y: 300.5, width: 185.5, height: 20)
      : CGRect(x: 240, y: 300, width: 186, height: 21)
    #expect(path.current == expected)
  }

  @Test func scrollingSkipsOnlyRegionsTooSmallToUse() {
    var path = SelectionTargets()
    path.update(at: point, in: display, candidates: [line, body], scrolling: true)
    #expect(path.current == body.intersection(display))
    #expect(!path.hasLevels)
    #expect(SelectionTargets.canScroll(CGRect(x: 0, y: 0, width: 60, height: 100)))
    #expect(!SelectionTargets.canScroll(CGRect(x: 0, y: 0, width: 59, height: 100)))
  }

  @Test func textBlockDoesNotCrossAGutterOrMessageBreak() {
    let next = line.offsetBy(dx: 0, dy: -28)
    let blocks = SelectionTargets.textBlocks([
      next, line.offsetBy(dx: 224, dy: 0),
      line.offsetBy(dx: 0, dy: 76), line,
    ])
    #expect(blocks.contains(line.union(next)))
    #expect(blocks.count == 1)
  }
}
