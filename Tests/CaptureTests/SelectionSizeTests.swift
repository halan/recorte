import Capture
import CoreGraphics
import Testing

@Test func dimensionsRespectTheEditedAxisDisplayAndMinimumSize() {
  let limit = CGSize(width: 1000, height: 600)
  let size = CGSize(width: 400, height: 300)
  #expect(SelectionSize.fitting(size, in: limit) == size)
  #expect(SelectionSize.fitting(size, in: limit, ratio: 2) == CGSize(width: 400, height: 200))
  #expect(
    SelectionSize.fitting(size, in: limit, ratio: 2, drivenBy: .height)
      == CGSize(width: 600, height: 300))
  #expect(SelectionSize.fitting(size, in: limit, ratio: 0.5) == CGSize(width: 300, height: 600))
  #expect(SelectionSize.fitting(size, in: limit, ratio: 0) == nil)
  #expect(SelectionSize.fitting(size, in: limit, ratio: 1000) == nil)
  #expect(SelectionSize.fitting(CGSize(width: 2, height: 150), in: limit) == nil)
  #expect(SelectionSize.fitting(CGSize(width: 1001, height: 100), in: limit) == nil)
}
