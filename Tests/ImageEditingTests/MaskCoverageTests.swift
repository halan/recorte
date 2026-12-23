import Foundation
import ImageEditing
import Testing

@Test func protectedTargetsFollowTheirOwnerAndClipOnlyForTheCurrentExport() {
  let owner = UUID(), target = UUID()
  var coverage = MaskCoverage()
  coverage.protect(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25), id: target, owner: owner)
  let document = CGRect(x: 0, y: 0, width: 200, height: 200)
  let images = [owner: CGRect(x: 20, y: 30, width: 120, height: 80)]
  let box = CGRect(x: 50, y: 70, width: 60, height: 20)
  let crop = CGRect(x: 50, y: 70, width: 10, height: 20)
  coverage.translateDocument(x: 12, y: 41)
  #expect(coverage.pending(covers: [], images: [:], output: document).isEmpty)
  #expect(coverage.pending(covers: [crop], images: images, output: crop).isEmpty)
  #expect(coverage.pending(covers: [crop], images: images, output: document).first?.region == box)
  #expect(
    coverage.pending(covers: [], images: [owner: document], output: document).first?.region
      == CGRect(x: 50, y: 100, width: 100, height: 50))
  coverage.dismiss([target])
  #expect(coverage.pending(covers: [], images: images, output: document).isEmpty)
}

@Test func documentTargetsMoveWhenCanvasGrowsOnTheLeft() {
  var coverage = MaskCoverage()
  let box = CGRect(x: 1, y: 2, width: 12, height: 20)
  coverage.protect(box)
  coverage.translateDocument(x: 60, y: 0)
  let output = CGRect(x: 0, y: 0, width: 100, height: 100)
  #expect(
    coverage.pending(covers: [box], images: [:], output: output).first?.region
      == box.offsetBy(dx: 60, dy: 0))
}
