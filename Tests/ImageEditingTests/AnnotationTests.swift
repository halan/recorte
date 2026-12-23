import CoreGraphics
import Foundation
import ImageEditing
import Testing

@Test func constrainShapesWithoutChangingTheDragQuadrant() {
  let start = CGPoint(x: 4, y: 5)
  let freehand = CGPoint(x: -2, y: 7)
  #expect(
    AnnotationTool.rectangle.constrainedEndpoint(from: start, to: freehand) == CGPoint(x: -2, y: 11)
  )
  #expect(AnnotationTool.draw.constrainedEndpoint(from: start, to: freehand) == freehand)
  let arrow = AnnotationTool.arrow.constrainedEndpoint(from: .zero, to: CGPoint(x: 4, y: 3))
  #expect(abs(hypot(arrow.x, arrow.y) - 5) < 0.0001)
  #expect(abs(arrow.x - arrow.y) < 0.0001)
}

@Test func undoHistoryIsBoundedAndNewEditsDiscardRedo() {
  var history = EditHistory<Int>(limit: 2)
  for value in 0...2 { history.checkpoint(value) }
  #expect(history.undo(3) == 2)
  #expect(history.undo(2) == 1)
  #expect(history.undo(1) == nil)
  #expect(history.redo(1) == 2)
  history.checkpoint(2)
  #expect(history.redo(4) == nil)
  #expect(history.undo(4) == 2)
}

@Test func historyBudgetCountsSharedImagesOnceAndKeepsOneLargeStep() {
  final class Image {
    let cost: Int
    init(_ cost: Int) { self.cost = cost }
  }
  var history = EditHistory<Image>(costLimit: 10) { [ObjectIdentifier($0): $0.cost] }
  let a = Image(6), b = Image(4), c = Image(5)
  for frame in [a, b, b, c] { history.checkpoint(frame) }
  var step = history.undo(c)
  #expect(step === c)
  step = history.undo(c)
  #expect(step === b)
  step = history.undo(b)
  #expect(step === b)
  #expect(!history.canUndo)
  history.checkpoint(a)
  history.checkpoint(Image(15))
  step = history.undo(b)
  #expect(step?.cost == 15)
  #expect(!history.canUndo && history.canRedo)
}
