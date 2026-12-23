import Foundation
import Testing
@testable import VideoStudio

@Test func pointerTrimFreezeSmoothAndInsert() throws {
  var track = PointerTrack()
  track.samples = [.init(0, .zero), .init(0.04, CGPoint(x: 1, y: 1)), .init(0.08, .zero), .init(0.6, nil)]
  #expect(track.position(0.04, start: 0, end: 1)?.x == 0.5)
  track.smooth = false
  #expect(track.position(0.04, start: 0, end: 1)?.x == 1)
  track.freeze = true
  #expect(track.position(0.9, start: 0, end: 1) == .zero)
  track.visible = false
  #expect(track.position(0.04, start: 0, end: 1) == nil)
  track.visible = true
  track.freeze = false
  track.samples.removeLast()
  track.insert(at: 0.1, adding: 0.2)
  #expect(track.position(0.2, start: 0, end: 1) == nil)
  #expect(track.valid(duration: 1))
  let copy = try JSONDecoder().decode(PointerTrack.self, from: JSONEncoder().encode(track))
  #expect(copy == track)
  track.samples.append(.init(1, CGPoint(x: -1, y: 0)))
  #expect(!track.valid(duration: 1))
}
