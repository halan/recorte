import Foundation

package protocol KeyframeValue: Codable, Equatable, Sendable {
  func interpolated(to end: Self, fraction: Double) -> Self
}

extension Double: KeyframeValue {
  package func interpolated(to end: Double, fraction t: Double) -> Double { self + (end - self) * t }
}

extension CGPoint: KeyframeValue {
  package func interpolated(to end: CGPoint, fraction t: Double) -> CGPoint {
    CGPoint(x: x + (end.x - x) * t, y: y + (end.y - y) * t)
  }
}

extension CGSize: KeyframeValue {
  package func interpolated(to end: CGSize, fraction t: Double) -> CGSize {
    CGSize(width: width + (end.width - width) * t, height: height + (end.height - height) * t)
  }
}

package enum Interpolation: String, Codable, Sendable {
  case hold, linear, smooth

  package func progress(_ fraction: Double) -> Double {
    let t = min(1, max(0, fraction))
    switch self {
    case .hold: return t >= 1 ? 1 : 0
    case .linear: return t
    case .smooth: return t * t * (3 - 2 * t)
    }
  }
}

/// Times are seconds relative to the start of the animated clip.
/// A key owns the interpolation to the next key. End values extend outwards.
package struct KeyframeTrack<Value: KeyframeValue>: Codable, Equatable, Sendable {
  package struct Key: Codable, Equatable, Sendable {
    package let time: Double
    package var value: Value
    package var motion: Interpolation
  }
  package private(set) var keys: [Key] = []
  package init() {}

  package func index(at time: Double) -> Int? {
    keys.firstIndex { abs($0.time - time) < 0.001 }
  }

  package func value(at time: Double, fallback: Value) -> Value {
    guard var a = keys.first else { return fallback }
    for b in keys.dropFirst() {
      if time < b.time {
        let fraction = a.motion.progress((time - a.time) / (b.time - a.time))
        return a.value.interpolated(to: b.value, fraction: fraction)
      }
      a = b
    }
    return a.value
  }

  package mutating func set(_ value: Value, at time: Double, motion: Interpolation? = nil) {
    guard time.isFinite, time >= 0 else { return }
    if let i = index(at: time) {
      keys[i].value = value
      if let motion { keys[i].motion = motion }
    } else {
      let inherited = keys.last(where: { $0.time < time })?.motion ?? .linear
      let i = keys.firstIndex { $0.time > time } ?? keys.count
      keys.insert(Key(time: time, value: value, motion: motion ?? inherited), at: i)
    }
  }

  package mutating func remove(at time: Double) {
    if let i = index(at: time) { keys.remove(at: i) }
  }

  package init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    keys = try container.decode([Key].self)
    var previous = -1.0
    for key in keys {
      guard key.time.isFinite, key.time >= 0, key.time - previous >= 0.001 else {
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid keyframe time")
      }
      previous = key.time
    }
  }

  package func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(keys)
  }
}
