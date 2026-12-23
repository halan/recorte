import Foundation
import Testing
import VideoStudio

@Test func genericKeyframeTrackHandlesOrderingAndDiscontinuities() throws {
  var track = KeyframeTrack<Double>()
  #expect(track.value(at: 0, fallback: 42) == 42)
  track.set(20, at: 3)
  track.set(0, at: 1, motion: .hold)
  track.set(99, at: -1)
  #expect(track.value(at: 0, fallback: -1) == 0)
  #expect(track.value(at: 2.999, fallback: -1) == 0)
  #expect(track.value(at: 3, fallback: -1) == 20)
  track.set(0, at: 1, motion: .linear)
  #expect(track.value(at: 1.5, fallback: -1) == 5)
  track.set(0, at: 1, motion: .smooth)
  #expect(track.keys.count == 2)
  #expect(track.value(at: 1.5, fallback: -1) == 3.125)
  #expect(track.value(at: 4, fallback: -1) == 20)
  let restored = try JSONDecoder().decode(KeyframeTrack<Double>.self, from: JSONEncoder().encode(track))
  #expect(restored == track)
  track.remove(at: 1)
  #expect(track.keys.count == 1)
  var dimensions = KeyframeTrack<CGSize>()
  dimensions.set(.zero, at: 0)
  dimensions.set(CGSize(width: 10, height: 20), at: 1)
  #expect(dimensions.value(at: 0.5, fallback: .zero) == CGSize(width: 5, height: 10))
}

@Test func cameraPositionAndStyleSurviveProjectCoding() throws {
  var clip = VideoOverlay(url: URL(fileURLWithPath: "/example.mov"), start: 2, duration: 5)
  let frame = CGSize(width: 640, height: 360)
  #expect(clip.box(in: frame, at: 0) == clip.corner.box(in: frame))
  clip.size = 0.5
  clip.rounding = 0.4
  clip.shade = 0
  clip.move(to: .zero, at: 0)
  clip.move(to: CGPoint(x: 2, y: 1), at: 4)
  let saved = try JSONDecoder().decode(VideoOverlay.self, from: JSONEncoder().encode(clip))
  #expect(saved == clip && saved.valid)
  #expect(saved.box(in: frame, at: 2) == CGRect(x: 230, y: 90, width: 180, height: 180))
  clip.size = 4
  #expect(!clip.valid)
}
