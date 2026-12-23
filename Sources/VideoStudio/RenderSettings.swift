import CoreGraphics
import Foundation

package struct RenderSettings: Codable, Equatable {
  package private(set) var start = 0.0, end = 0.0
  package var speed = 1.0
  package var mute = false, gif = false, background = false
  package var zoom = 1.0, fps = 15, width = 0
  package var videoFPS: Int?
  package var padding = 48
  package var color = "333663"
  package private(set) var cues: [ZoomCue] = []
  // Older projects contain zooms but no source click events.
  package private(set) var clicks: [MovieClick]?
  package var highlightClicks: Bool?
  package var clickSize: Int?
  package var pointer: PointerTrack?
  package var cornerRadius: Int?
  package var overlay: VideoOverlay?
  package var shadow: Bool?
  package static let colors = [
    "333663", "132635", "2856A3", "9D466B", "17171A", "F3F3F5", "A1CFC4", "BDD1FD", "F0C6BA",
  ]

  package init(
    start: Double = 0, end: Double, speed: Double = 1, gif: Bool = false,
    background: Bool = false, zoom: Double = 1, fps: Int = 15
  ) {
    self.start = start
    self.end = end
    self.speed = speed
    self.gif = gif
    self.background = background
    self.zoom = zoom
    self.fps = fps
  }

  /// Keep events on the same source frames when the playhead splits a clip.
  package mutating func insert(at position: Double, adding length: Double, duration: Double) {
    pointer?.insert(at: position, adding: length)
    if let time = overlay?.start, time >= position { overlay?.start += length }
    if position < start { start += length }
    if position <= end { end = min(duration, end + length) }
    for index in cues.indices {
      if cues[index].start >= position { cues[index].start += length }
      if cues[index].end > position { cues[index].end = min(duration, cues[index].end + length) }
    }
    clicks = clicks?.map { click in
      var moved = click
      if click.time >= position { moved.time = min(duration, click.time + length) }
      return moved
    }
  }

  package func frameSize(pixels: CGSize) -> CGSize {
    let w = max(2, min(width > 0 ? width : Int(pixels.width), Int(pixels.width)) / 2 * 2)
    let h = max(2, Int((Double(w) * pixels.height / max(1, pixels.width) / 2).rounded()) * 2)
    return CGSize(width: w, height: h)
  }

  package func valid(for duration: Double) -> Bool {
    if let overlay {
      guard overlay.valid, overlay.start >= 0, overlay.start < duration, overlay.duration.isFinite,
        overlay.duration > 0
      else { return false }
    }
    if let pointer, !pointer.valid(duration: duration) { return false }
    guard duration.isFinite, start >= 0, end <= duration, end > start,
      [0.5, 1, 1.5, 2].contains(speed),
      [0, 24, 30, 60].contains(videoFPS ?? 0), [10, 15, 24].contains(fps),
      [0, 640, 960, 1280, 1920].contains(width),
      [1, 1.25, 1.5, 2].contains(zoom), (0...160).contains(padding), padding.isMultiple(of: 2),
      Self.colors.contains(color), cues.count <= 48,
      (0...48).contains(cornerRadius ?? 0), (12...120).contains(clickSize ?? 48),
      (clicks ?? []).count <= 48,
      (clicks ?? []).allSatisfy({
        (0...duration).contains($0.time) && (0...1).contains($0.x) && (0...1).contains($0.y)
      }),
      Set(cues.map(\.id)).count == cues.count
    else { return false }
    var previous = 0.0
    for cue in cues.sorted(by: { $0.start < $1.start }) {
      guard cue.start >= previous, cue.end <= duration, cue.end - cue.start >= 0.13,
        (0...1).contains(cue.x), (0...1).contains(cue.y), (1...4).contains(cue.amount)
      else { return false }
      previous = cue.end
    }
    return true
  }

  package mutating func addZoom(at time: Double, x: Double = 0.5, y: Double = 0.5) -> UUID? {
    guard time >= start, time <= end, cues.count < 48, (0...1).contains(x), (0...1).contains(y),
      !cues.contains(where: { time > $0.start && time < $0.end })
    else { return nil }
    let left = max(start, cues.filter { $0.end <= time }.map(\.end).max() ?? start)
    let right = min(end, cues.filter { $0.start >= time }.map(\.start).min() ?? end)
    guard right - left >= 0.15 else { return nil }
    let a = max(left, min(time - 0.4, right - 1.8))
    let cue = ZoomCue(start: a, end: min(right, a + 1.8), x: x, y: y)
    cues.append(cue)
    return cue.id
  }

  package mutating func addClickZooms(_ clicks: [MovieClick]) {
    guard !clicks.isEmpty else { return }
    let samples = clicks.filter { $0.time >= start && $0.time < end }.prefix(48)
    self.clicks = Array(samples)
    for click in samples {
      if let last = cues.last, click.time - last.end < 0.35 { continue }
      _ = addZoom(at: click.time, x: click.x, y: click.y)
    }
  }

  package func pose(at time: Double) -> (scale: Double, x: Double, y: Double) {
    guard let cue = cues.first(where: { time >= $0.start && time <= $0.end }) else {
      return (zoom, 0.5, 0.5)
    }
    let progress = cue.progress(at: time)
    let focus = zoom == 1 ? 1 : progress
    return (
      zoom * (1 + (cue.amount - 1) * progress),
      0.5 + focus * (cue.x - 0.5), 0.5 + focus * (cue.y - 0.5)
    )
  }

  package enum TrimEdge { case start, end }

  /// Trimming does not delete cues. Expanding the trim restores their original effect.
  package mutating func trim(
    _ edge: TrimEdge, to value: Double, minimumGap: Double, duration: Double
  ) -> Double {
    guard duration.isFinite, duration > 0, value.isFinite, minimumGap.isFinite, minimumGap > 0
    else {
      return edge == .start ? start : end
    }
    let gap = min(duration, minimumGap)
    switch edge {
    case .start:
      start = max(0, min(value, end - gap))
      return start
    case .end:
      end = min(duration, max(start + gap, value))
      return end
    }
  }

  package func cue(_ id: UUID) -> ZoomCue? {
    cues.first { $0.id == id }
  }

  /// Drag offsets are relative to the initial position, even after multiple gesture updates.
  package mutating func moveZoom(_ original: ZoomCue, offset: Double, duration: Double) -> ZoomCue? {
    guard let index = cues.firstIndex(where: { $0.id == original.id }),
      duration.isFinite, duration > 0, offset.isFinite
    else { return nil }
    let length = original.end - original.start
    let others = cues.filter { $0.id != original.id }
    let left = others.filter { $0.end <= original.start }.map(\.end).max() ?? 0
    let right = rightBoundary(of: original, duration: duration)
    guard original.end <= duration,
      !others.contains(where: { $0.start < original.end && $0.end > original.start })
    else { return nil }
    let next = max(left, min(right - length, original.start + offset))
    cues[index].start = next
    cues[index].end = min(right, next + length)
    return cues[index]
  }

  /// Keep the opposite edge fixed and never cross a neighboring cue.
  package mutating func dragZoomEdge(
    _ edge: TrimEdge, of original: ZoomCue, offset: Double, duration: Double
  ) -> ZoomCue? {
    guard let index = cues.firstIndex(where: { $0.id == original.id }),
      offset.isFinite, duration.isFinite, original.end <= duration
    else { return nil }
    let minimum = min(0.15, original.end - original.start)
    switch edge {
    case .start:
      let left =
        cues.filter { $0.id != original.id && $0.end <= original.start }.map(\.end).max() ?? 0
      cues[index].start = min(original.end - minimum, max(left, original.start + offset))
    case .end:
      let right = rightBoundary(of: original, duration: duration)
      cues[index].end = max(original.start + minimum, min(right, original.end + offset))
    }
    return cues[index]
  }

  private func rightBoundary(of cue: ZoomCue, duration: Double) -> Double {
    min(
      duration,
      cues.filter { $0.id != cue.id && $0.start >= cue.end }.map(\.start).min() ?? duration)
  }

  package func maximumLength(for cue: ZoomCue, duration: Double) -> Double {
    max(0, rightBoundary(of: cue, duration: duration) - cue.start)
  }

  package mutating func resizeZoom(_ id: UUID, length: Double, duration: Double) -> ZoomCue? {
    guard let index = cues.firstIndex(where: { $0.id == id }),
      duration.isFinite, duration > 0, length.isFinite
    else { return nil }
    let cue = cues[index]
    let right = rightBoundary(of: cue, duration: duration)
    guard right - cue.start >= 0.13 else { return nil }
    cues[index].end = min(right, cue.start + max(0.15, length))
    return cues[index]
  }

  package mutating func setZoomAmount(_ id: UUID, amount: Double) {
    guard let index = cues.firstIndex(where: { $0.id == id }), amount.isFinite else { return }
    cues[index].amount = min(4, max(1.1, amount))
  }

  /// Map a normalized point in the magnified preview back to its original frame.
  package mutating func focusZoom(_ id: UUID, at point: CGPoint, time: Double) -> ZoomCue? {
    guard let index = cues.firstIndex(where: { $0.id == id }),
      point.x.isFinite, point.y.isFinite, time.isFinite
    else { return nil }
    let pose = pose(at: time)
    func unscale(_ coordinate: Double, anchor: Double) -> Double {
      min(1, max(0, (coordinate + (pose.scale - 1) * anchor) / pose.scale))
    }
    cues[index].x = unscale(point.x, anchor: pose.x)
    cues[index].y = unscale(point.y, anchor: pose.y)
    return cues[index]
  }

  package mutating func setTransition(_ id: UUID, _ transition: ZoomCue.Transition) {
    guard let index = cues.firstIndex(where: { $0.id == id }) else { return }
    cues[index].transition = transition
  }

  // The renderer uses anchors (fraction of available travel), not the crop center.
  package func focusRect(for cue: ZoomCue) -> CGRect {
    let side = 1 / (zoom * cue.amount)
    return CGRect(x: cue.x * (1 - side), y: cue.y * (1 - side), width: side, height: side)
  }

  package mutating func centerFocus(_ id: UUID, on center: CGPoint) {
    guard let i = cues.firstIndex(where: { $0.id == id }),
      center.x.isFinite, center.y.isFinite
    else { return }
    let side = focusRect(for: cues[i]).width
    guard side < 1 else { return }
    func anchor(_ value: CGFloat) -> Double {
      min(1, max(0, (value - side / 2) / (1 - side)))
    }
    cues[i].x = anchor(center.x)
    cues[i].y = anchor(center.y)
  }

  package var orderedCues: [ZoomCue] { cues.sorted { $0.start < $1.start } }

  package mutating func removeZoom(_ id: UUID) {
    cues.removeAll { $0.id == id }
  }
}
