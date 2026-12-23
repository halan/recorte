import Capture
import Foundation
import Testing

private let halfPoint = CGSize(width: 12.5, height: 20)

@Test func rulerRespectsLocaleButEmitsValidCode() {
  var format = RulerFormat(ratio: true, locale: Locale(identifier: "pt_BR"))
  #expect(format.label(halfPoint, scale: 2) == "25 × 40 px · 12,5 × 20 pt · 5:8")
  format.copy = .css
  #expect(format.clipboard(halfPoint, scale: 2) == "width: 12.5px;\nheight: 20px;")
  format.copy = .sassHeight
  #expect(format.clipboard(halfPoint, scale: 2) == "height: 20px\nwidth: 12.5px")
  format.unit = .pixels
  #expect(format.clipboard(halfPoint, scale: 2) == "height: 40px\nwidth: 25px")
}

@Test func rulerRoundsOnlyWhenRequested() {
  var format = RulerFormat(unit: .rounded, copy: .heightFirst)
  #expect(format.label(halfPoint, scale: 2) == "13 × 20 pt")
  #expect(format.clipboard(halfPoint, scale: 2) == "20, 13")
  format.unit = .both
  format.copy = .dimensions
  #expect(format.clipboard(halfPoint, scale: 2) == "12.5 × 20")
  #expect(format.label(CGSize(width: 12, height: 20), scale: 1) == "12 × 20 px")
}
@Test func verticalDistancesRetainTheirAxis() {
  let format = RulerFormat(unit: .points, copy: .cssHeight, ratio: true)
  let size = CGSize(width: 0, height: 30)
  #expect(format.clipboard(size, scale: 2) == "height: 30px;")
  #expect(format.label(size, scale: 2) == "30 pt")
  #expect(format.label(.zero, scale: 2).isEmpty)
}
