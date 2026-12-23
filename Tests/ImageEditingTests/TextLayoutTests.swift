import CoreGraphics
import ImageEditing
import Testing

struct TextLayoutTests {
  private func line(_ y: CGFloat, x: CGFloat = 10) -> TextLayout.Line {
    TextLayout.Line(
      words: [0, 1, 2].map { offset in
        CGRect(x: x + CGFloat(offset * 35), y: y, width: 30, height: 14)
      })!
  }

  @Test func selectAWordOrDragInEitherDirection() {
    let layout = TextLayout(lines: [line(50)])
    let start = CGPoint(x: 56, y: 55)
    let end = CGPoint(x: 94, y: 58)
    #expect(
      layout.selection(from: start, to: start) == [CGRect(x: 45, y: 50, width: 30, height: 14)])
    let forward = layout.selection(from: start, to: end)
    #expect(forward == [CGRect(x: 45, y: 50, width: 65, height: 14)])
    #expect(layout.selection(from: end, to: start) == forward)
    #expect(layout.selection(from: .zero, to: end).isEmpty)
    #expect(TextLayout.Line(words: [.zero, .null]) == nil)
  }

  @Test func multipleLinesSkipOtherColumnsAndDistantRows() {
    let layout = TextLayout(lines: [line(40), line(64), line(88), line(64, x: 190), line(-25)])
    let start = CGPoint(x: 50, y: 96)
    let end = CGPoint(x: 58, y: 46)
    let selected = layout.selection(from: start, to: end)
    #expect(
      selected == [
        CGRect(x: 45, y: 88, width: 65, height: 14),
        CGRect(x: 10, y: 64, width: 100, height: 14),
        CGRect(x: 10, y: 40, width: 65, height: 14),
      ])
    #expect(layout.selection(from: end, to: start) == Array(selected.reversed()))
    #expect(layout.selection(from: start, to: CGPoint(x: 58, y: -20)) == selected)
  }

  @Test func modifiersOverrideTheSelectedModeForOneStroke() {
    #expect(MarkerMode.text.resolved(hasText: true, shift: false, option: false) == .text)
    #expect(MarkerMode.text.resolved(hasText: false, shift: false, option: false) == .freehand)
    #expect(MarkerMode.text.resolved(hasText: true, shift: true, option: false) == .straight)
    #expect(MarkerMode.straight.resolved(hasText: true, shift: false, option: true) == .freehand)
  }
}
