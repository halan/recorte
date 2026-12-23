import Foundation

package struct VideoOverlay: Codable, Equatable {
  package enum Corner: String, CaseIterable, Codable {
    case bottomRight, bottomLeft, topRight, topLeft
    package var right: Bool { self == .bottomRight || self == .topRight }
    package var bottom: Bool { self == .bottomRight || self == .bottomLeft }

    /// Top-left coordinates shared by preview and encoder.
    package func box(in size: CGSize) -> CGRect {
      let unit = min(size.width, size.height)
      let side = max(2, floor(unit * 0.12) * 2)
      let gap = floor(unit * 0.02) * 2
      return CGRect(
        x: right ? size.width - side - gap : gap,
        y: bottom ? size.height - side - gap : gap, width: side, height: side)
    }

    package func avoiding(_ pointer: CGPoint, focus: CGRect?, in size: CGSize) -> Self {
      let candidates = [self] + Self.allCases.filter { $0 != self }
      func clear(_ corner: Self) -> Bool {
        !corner.box(in: size).insetBy(dx: -20, dy: -20).contains(pointer)
      }
      return candidates.first { corner in
        clear(corner) && !(focus?.intersects(corner.box(in: size)) ?? false)
      } ?? candidates.first(where: clear) ?? self
    }
  }

  package var file: String
  package var start: Double
  package var duration: Double
  package var corner: Corner = .bottomRight
  package var position: KeyframeTrack<CGPoint>?
  package var track: KeyframeTrack<CGPoint> { position ?? .init() }
  package var frames: [KeyframeTrack<CGPoint>.Key] { track.keys }
  package var size: Double?
  package var rounding: Double?
  package var shade: Double?
  package var valid: Bool {
    guard (0.08...0.75).contains(size ?? 0.24), (0...1).contains(rounding ?? 1),
      (0...1).contains(shade ?? 0.35), frames.count <= 64
    else { return false }
    var previous = -1.0
    for key in frames {
      guard key.time > previous, key.time >= 0, key.time < duration,
        (0...1).contains(key.value.x), (0...1).contains(key.value.y)
      else { return false }
      previous = key.time
    }
    return true
  }

  package func point(at time: Double) -> CGPoint {
    track.value(at: time, fallback: CGPoint(x: corner.right ? 1 : 0, y: corner.bottom ? 1 : 0))
  }

  package func canMove(at time: Double) -> Bool {
    time >= 0 && time < duration && (frames.count < 64 || track.index(at: time) != nil)
  }

  package mutating func move(to point: CGPoint, at time: Double, motion: Interpolation? = nil) {
    guard canMove(at: time) else { return }
    let p = CGPoint(x: min(1, max(0, point.x)), y: min(1, max(0, point.y)))
    var next = track
    next.set(p, at: time, motion: motion)
    position = next
  }

  package func travel(in frame: CGSize) -> CGRect {
    let unit = min(frame.width, frame.height)
    let side = max(2, floor(unit * (size ?? 0.24) / 2) * 2)
    let gap = floor(unit * 0.02) * 2
    return CGRect(
      x: gap, y: gap, width: frame.width - side - gap * 2,
      height: frame.height - side - gap * 2)
  }

  package func box(in frame: CGSize, at time: Double) -> CGRect {
    let range = travel(in: frame)
    let side = frame.width - range.width - 2 * range.minX
    let p = point(at: time)
    return CGRect(
      x: range.minX + range.width * p.x, y: range.minY + range.height * p.y,
      width: side, height: side)
  }

  package init(url: URL, start: Double, duration: Double) {
    file = url.path
    self.start = start
    self.duration = duration
  }
  package var url: URL { URL(fileURLWithPath: file) }
}
