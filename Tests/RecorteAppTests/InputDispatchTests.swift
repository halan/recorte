import AppKit
import ImageEditing
import Testing

@testable import RecorteApp

@Test @MainActor func annotationHitTestingRespectsToolOrderAndShape() {
  let canvas = Canvas(NSImage(size: NSSize(width: 200, height: 200)))
  canvas.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
  let a = CGPoint(x: 10, y: 10)
  let b = CGPoint(x: 190, y: 190)
  canvas.marks = [
    Mark(tool: .rectangle, a: a, b: b), Mark(tool: .ellipse, a: a, b: b),
    Mark(tool: .blackout, a: a, b: b),
  ]
  let center = CGPoint(x: 100, y: 100)
  canvas.tool = .select
  #expect(canvas.markIndex(at: center) == 1)
  #expect(canvas.markIndex(at: a) == 0)
  canvas.tool = .arrow
  #expect(canvas.markIndex(at: center) == nil)
}

@Test @MainActor func recordingShortcutsRequireRecordingAndIgnoreSpaceRepeat() throws {
  let view = RegionView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
  func space(repeatKey: Bool) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ",
        isARepeat: repeatKey, keyCode: 49))
  }
  let down = try space(repeatKey: false)
  let repeated = try space(repeatKey: true)
  #expect(!view.handleRecordingKey(down))
  view.recordAction = { _ in Issue.record("Unexpected recording") }
  #expect(view.handleRecordingKey(down))
  #expect(view.choosingWindow)
  #expect(!view.handleRecordingKey(repeated))
  #expect(view.choosingWindow)
  #expect(view.handleRecordingKey(down))
  #expect(!view.choosingWindow)
}
