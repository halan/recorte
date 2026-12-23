import Foundation

package struct PointerTrack: Codable, Equatable, Sendable {
  package struct Sample: Codable, Equatable, Sendable {
    package var time: Double
    package var point: CGPoint?
    package init(_ time: Double, _ point: CGPoint?) { self.time = time; self.point = point }
  }

  package var samples: [Sample] = []
  package var size = 42
  package var visible = true
  package var smooth = true
  package var freeze = false
  package init() {}

  package func valid(duration: Double) -> Bool {
    guard (18...120).contains(size) else { return false }
    var last = -1.0
    for sample in samples {
      guard sample.time > last, (0...duration).contains(sample.time) else { return false }
      if let p = sample.point, !((0...1).contains(p.x) && (0...1).contains(p.y)) { return false }
      last = sample.time
    }
    return true
  }

  package mutating func insert(at time: Double, adding length: Double) {
    let index = samples.firstIndex(where: { $0.time >= time }) ?? samples.endIndex
    for i in index..<samples.count { samples[i].time += length }
    samples.insert(Sample(time, nil), at: index)
  }

  // Use the same source-time interpolation in the editor and in FFmpeg.
  package func position(_ time: Double, start: Double, end: Double) -> CGPoint? {
    guard visible, time >= start, time <= end else { return nil }
    let t = freeze ? min(time, max(start, end - 0.6)) : time
    var lo = 0, hi = samples.count
    while lo < hi {
      let mid = (lo + hi) / 2
      if samples[mid].time <= t { lo = mid + 1 } else { hi = mid }
    }
    guard lo > 0, let p = samples[lo - 1].point else { return nil }
    guard smooth, lo < samples.count, let next = samples[lo].point else { return p }
    let dt = samples[lo].time - samples[lo - 1].time
    guard dt > 0, dt < 0.15 else { return p }
    func average(_ index: Int, _ center: CGPoint) -> CGPoint {
      var value = center
      for neighbor in [index - 1, index + 1] where samples.indices.contains(neighbor) {
        if let point = samples[neighbor].point, abs(samples[neighbor].time - samples[index].time) < 0.15 {
          value.x += (point.x - center.x) * 0.25
          value.y += (point.y - center.y) * 0.25
        }
      }
      return value
    }
    let a = average(lo - 1, p), b = average(lo, next)
    let f = (t - samples[lo - 1].time) / dt
    return CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
  }
}
