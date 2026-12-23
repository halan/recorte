import CoreGraphics
import Foundation
import Testing
import VideoStudio

@Test func studioZoomIsSmoothAndNonOverlapping() throws {
  var settings = RenderSettings(end: 6)
  _ = settings.addZoom(at: 0, x: 0.2, y: 0.7)
  let duplicate = settings.addZoom(at: 1)
  #expect(duplicate == nil)
  #expect(settings.pose(at: 0).scale == 1)
  #expect(abs(settings.pose(at: 0.175).scale - 1.4) < 0.0001)
  #expect(settings.pose(at: 1).scale == 1.8)
  #expect(settings.pose(at: 1).x == 0.2)
  #expect(settings.pose(at: 2).scale == 1)
  _ = settings.addZoom(at: 6)
  #expect(settings.valid(for: 6))
}

@Test func studioProjectRoundTrip() throws {
  var settings = RenderSettings(start: 1, end: 4)
  _ = settings.addZoom(at: 2)
  let project = MovieProject(filename: "Sample.mov", settings: settings)
  let saved = try JSONEncoder().encode(project)
  let restored = try JSONDecoder().decode(MovieProject.self, from: saved)
  #expect(restored.settings.cues == settings.cues)
  let path = URL(fileURLWithPath: "/tmp/Test.recortevideo")
  let movie = try restored.movie(beside: path)
  #expect(movie.lastPathComponent == "Sample.mov")
  #expect(throws: CocoaError.self) {
    try MovieProject(filename: "../outside.mov", settings: settings).movie(beside: path)
  }
  settings.color = "unknown"
  #expect(!settings.valid(for: 4))
}

@Test func studioClickBoundsAndGrouping() throws {
  let bounds = CGRect(x: -800, y: 50, width: 400, height: 300)
  #expect(MovieClick(time: 1, point: .zero, bounds: bounds) == nil)
  let point = CGPoint(x: -700, y: 200)
  let clicks = [1.0, 1.2, 3.5, 7].compactMap { MovieClick(time: $0, point: point, bounds: bounds) }
  var edit = RenderSettings(end: 6)
  edit.addClickZooms(clicks)
  #expect(edit.cues.count == 2)
  let cue = try #require(edit.cues.first)
  #expect(cue.x == 0.25 && cue.y == 0.5)
  #expect(edit.valid(for: 6))
}

@Test func studioBaseZoomReturnsToCenter() throws {
  var edit = RenderSettings(end: 6, zoom: 1.5)
  _ = edit.addZoom(at: 1, x: 0.9, y: 0.2)
  let cue = try #require(edit.cues.first)
  #expect(edit.pose(at: cue.start).x == 0.5)
  #expect(edit.pose(at: cue.end).y == 0.5)
  #expect(edit.pose(at: 1.3).x == 0.9)
}
