import Foundation
import Testing
@testable import RecorteApp

@Test(arguments: [CGFloat(1), CGFloat(2)])
func privacyIndicatorTracksVisibleRegions(scale: CGFloat) {
  let first = CGRect(x: 20, y: 30, width: 90, height: 15)
  let second = first.offsetBy(dx: 0, dy: 40)
  let pixels = CGAffineTransform(scaleX: scale, y: scale)
  func indicator(_ masks: [CGRect], failed: Bool = false, empty: Bool = false) -> PrivacyIndicator {
    PrivacyIndicator.resolve(
      detections: empty ? [] : [first.applying(pixels), second.applying(pixels)],
      pixelSize: CGSize(width: 200 * scale, height: 100 * scale),
      canvasSize: CGSize(width: 200, height: 100), masks: masks, failed: failed)
  }
  #expect(indicator([]) == .detected(2))
  #expect(indicator([first]) == .detected(1))
  #expect(indicator([first, second]) == .masks(2))
  #expect(indicator([first.union(second)]) == .masks(1))
  #expect(indicator([first, second.offsetBy(dx: 1 / scale, dy: 0)]) == .detected(1))
  #expect(indicator([], empty: true) == .none)
  #expect(indicator([first], empty: true) == .masks(1))
  #expect(indicator([], failed: true, empty: true) == .incomplete)
}
