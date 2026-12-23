import CoreGraphics
import Foundation
import Testing
import VideoStudio

struct VideoEditorTests {
  @Test func projectsWithoutCameraOptionsStillOpen() throws {
    let data = Data(
      """
      {"start":0,"end":5,"speed":1,"mute":false,"gif":false,"background":false,
       "zoom":1,"fps":15,"width":0,"padding":48,"color":"333663",
       "cues":[{"id":"092EBF10-A358-4110-8B35-EBAB0A839E6A","start":1,"end":2,"amount":2,"x":0,"y":1}]}
      """.utf8)
    let edit = try JSONDecoder().decode(RenderSettings.self, from: data)
    #expect(edit.valid(for: 5))
    #expect(edit.clicks == nil && edit.cornerRadius == nil && edit.shadow == nil)
    let cue = try #require(edit.cues.first)
    #expect(cue.transition == nil)
    #expect(abs(cue.progress(at: 1.175) - 0.5) < 1e-9)
    #expect(edit.pose(at: 1.5).scale == 2)
  }

  @Test func transitionsAndFocusMatchTheSourceCrop() throws {
    var edit = RenderSettings(end: 5, zoom: 2)
    let added = edit.addZoom(at: 1)
    let id = try #require(added)
    edit.setZoomAmount(id, amount: 2)
    edit.centerFocus(id, on: CGPoint(x: 0.25, y: 1))
    for mode in ZoomCue.Transition.allCases {
      edit.setTransition(id, mode)
      let cue = try #require(edit.cue(id))
      let rect = edit.focusRect(for: cue)
      #expect(rect == CGRect(x: 0.125, y: 0.75, width: 0.25, height: 0.25))
      #expect(edit.pose(at: cue.start).scale == 2)
      #expect(edit.pose(at: cue.start + cue.ramp).scale == 4)
      let quarter = cue.progress(at: cue.start + cue.ramp / 4)
      let expected = mode == .linear ? 0.25 : mode == .quick ? 0.578125 : (1 - cos(.pi / 4)) / 2
      #expect(abs(quarter - expected) < 1e-9)
      #expect(abs(quarter - cue.progress(at: cue.end - cue.ramp / 4)) < 1e-9)
    }
  }

  @Test func clickTrackSurvivesZoomDeletionAndProjectRoundTrip() throws {
    var edit = RenderSettings(end: 5)
    let click = try #require(
      MovieClick(time: 1, point: .zero, bounds: CGRect(x: 0, y: 0, width: 100, height: 100)))
    edit.addClickZooms([click])
    let cue = try #require(edit.cues.first)
    edit.removeZoom(cue.id)
    edit.highlightClicks = true
    edit.clickSize = 72
    edit.cornerRadius = 36
    edit.shadow = true
    let saved = try JSONEncoder().encode(edit)
    let loaded = try JSONDecoder().decode(RenderSettings.self, from: saved)
    #expect(loaded == edit && loaded.clicks == [click] && loaded.cues.isEmpty)
    #expect(loaded.valid(for: 5))
    edit.cornerRadius = 49
    #expect(!edit.valid(for: 5))
    edit.cornerRadius = 0
    edit.clickSize = -1
    #expect(!edit.valid(for: 5))
  }
}
@Test func zoomEdgeDragsKeepTheOppositeEdgeAndRespectNeighbors() throws {
  var edit = RenderSettings(end: 12)
  for t in [1.0, 5.0, 9.0] { _ = edit.addZoom(at: t) }
  let cue = edit.cues[1]
  _ = edit.dragZoomEdge(.start, of: cue, offset: -20, duration: 12)
  #expect(edit.cues[1].start == edit.cues[0].end)
  #expect(edit.cues[1].end == cue.end)
  _ = edit.dragZoomEdge(.start, of: cue, offset: 0, duration: 12)
  #expect(edit.cues[1] == cue)
  _ = edit.dragZoomEdge(.end, of: cue, offset: 20, duration: 12)
  #expect(edit.cues[1].end == edit.cues[2].start)
  #expect(edit.cues[1].start == cue.start)
  _ = edit.dragZoomEdge(.end, of: cue, offset: -20, duration: 12)
  #expect(abs(edit.cues[1].end - cue.start - 0.15) < 1e-8)
  #expect(edit.valid(for: 12))
}
