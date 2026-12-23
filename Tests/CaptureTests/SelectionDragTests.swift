import Capture
import CoreGraphics
import Testing

@Test func shiftChoosesAnAxisForRulersAndASquareForCrops() {
  let bounds = CGRect(x: 0, y: 0, width: 400, height: 200)
  func drag(ruler: Bool) -> SelectionDrag {
    SelectionDrag(
      point: CGPoint(x: 130, y: 140), start: CGPoint(x: 40, y: 120),
      original: .zero, current: .zero, bounds: bounds, scale: 2, ruler: ruler, shift: true)
  }
  #expect(drag(ruler: true).box == CGRect(x: 40, y: 120, width: 90, height: 0))
  #expect(drag(ruler: false).box == CGRect(x: 40, y: 120, width: 80, height: 80))
}

@Test func movingSelectionKeepsRetinaPrecisionAndClampsToDisplay() {
  let box = CGRect(x: 40, y: 20, width: 88, height: 42)
  let drag = SelectionDrag(
    point: CGPoint(x: 45.5, y: 200), start: box.origin,
    original: box, current: box, bounds: CGRect(x: 0, y: 0, width: 150, height: 120),
    scale: 2, moving: true)
  #expect(drag.box == CGRect(x: 45.5, y: 78, width: 88, height: 42))
}
