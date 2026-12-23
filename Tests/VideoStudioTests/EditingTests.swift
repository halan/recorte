import CoreGraphics
import Foundation
import Testing
import VideoStudio

struct EditingTests {
  @Test func insertingATakeMovesTrimClicksAndZoomTogether() throws {
    var edit = RenderSettings(start: 1, end: 8)
    let click = try #require(
      MovieClick(
        time: 5, point: CGPoint(x: 60, y: 40),
        bounds: CGRect(x: 0, y: 0, width: 100, height: 80)))
    edit.addClickZooms([click])
    let cue = try #require(edit.cues.first)
    edit.insert(at: 3, adding: 2, duration: 11)
    #expect(edit.start == 1 && edit.end == 10)
    #expect(edit.clicks?.first?.time == 7)
    #expect(edit.cue(cue.id)?.start == cue.start + 2)
    #expect(edit.valid(for: 11))
  }

  @Test func trimsStayInsideTheMovieAndLeaveCuesIntact() {
    var edit = RenderSettings(end: 9)
    _ = edit.addZoom(at: 3)
    let cues = edit.cues
    #expect(edit.trim(.start, to: -1, minimumGap: 1, duration: 9) == 0)
    #expect(edit.trim(.start, to: 10, minimumGap: 1, duration: 9) == 8)
    #expect(edit.trim(.end, to: 0, minimumGap: 0.5, duration: 9) == 8.5)
    #expect(edit.trim(.end, to: .nan, minimumGap: 0.5, duration: 9) == 8.5)
    #expect(edit.cues == cues)
    #expect(edit.valid(for: 9))
  }

  @Test func zoomDragOffsetsDoNotAccumulateOrCrossNeighbors() throws {
    var edit = RenderSettings(end: 10)
    _ = edit.addZoom(at: 0)
    _ = edit.addZoom(at: 4)
    _ = edit.addZoom(at: 8)
    let original = edit.cues[1]
    let leftResult = edit.moveZoom(original, offset: -30, duration: 10)
    let left = try #require(leftResult)
    #expect(left.start == edit.cues[0].end)
    let rightResult = edit.moveZoom(original, offset: 30, duration: 10)
    let right = try #require(rightResult)
    #expect(right.end == edit.cues[2].start)
    let restoredResult = edit.moveZoom(original, offset: 0, duration: 10)
    let restored = try #require(restoredResult)
    #expect(restored == original)
    let resizedResult = edit.resizeZoom(original.id, length: 80, duration: 10)
    let resized = try #require(resizedResult)
    #expect(resized.end == edit.cues[2].start)
    #expect(edit.valid(for: 10))
    edit.removeZoom(original.id)
    #expect(edit.moveZoom(original, offset: 2, duration: 10) == nil)
    #expect(edit.cue(original.id) == nil)
  }

  @Test func inverseZoomMapsThePreviewToSourceCoordinates() throws {
    var edit = RenderSettings(end: 5)
    #expect(edit.addZoom(at: 1, x: .infinity, y: 0.5) == nil)
    let idResult = edit.addZoom(at: 1)
    let id = try #require(idResult)
    edit.setZoomAmount(id, amount: 2)
    let focusedResult = edit.focusZoom(id, at: CGPoint(x: 1, y: 0), time: 1.2)
    let focused = try #require(focusedResult)
    #expect(focused.x == 0.75 && focused.y == 0.25)
    edit.setZoomAmount(id, amount: 100)
    #expect(edit.cue(id)?.amount == 4)
    #expect(edit.valid(for: 5))
  }
}
