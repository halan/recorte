import CoreGraphics

extension EdgeMap {
  /// Require four independent boundaries. The second pass through the center
  /// finds the full diameter even when the pointer is off-center on a round avatar.
  package func object(at point: CGPoint) -> CGRect? {
    guard CGRect(x: 0, y: 0, width: points(width), height: points(height)).contains(point)
    else { return nil }
    func probe(_ p: CGPoint) -> CGRect? {
      let px = pixel(p.x, horizontal: true)
      let py = pixel(p.y, horizontal: false)
      guard let left = outerEdge(px, cross: py, horizontal: true, direction: -1),
        let right = outerEdge(px, cross: py, horizontal: true, direction: 1),
        let low = outerEdge(py, cross: px, horizontal: false, direction: -1),
        let high = outerEdge(py, cross: px, horizontal: false, direction: 1),
        right - left >= Int(8 * scale), high - low >= Int(8 * scale)
      else { return nil }
      return CGRect(
        x: points(left), y: points(low), width: points(right - left), height: points(high - low))
    }
    guard let initial = probe(point) else { return nil }
    let centered = probe(CGPoint(x: initial.midX, y: initial.midY)) ?? initial
    for box in [centered, initial] where box.contains(point) {
      guard box.width * box.height < points(width) * points(height) * 0.85,
        box.width / box.height < 30, box.height / box.width < 30
      else { continue }
      if supportsPerimeter(box) { return box }
    }
    return nil
  }

  /// Four unrelated marks can intersect the same pair of scanlines. Verify
  /// each proposed side away from the pointer, allowing curved silhouettes.
  private func supportsPerimeter(_ box: CGRect) -> Bool {
    func side(_ value: CGFloat, horizontal: Bool) -> Bool {
      let edge = pixel(value, horizontal: horizontal)
      let limit = horizontal ? width : height
      let span = horizontal ? box.height : box.width
      let start = horizontal ? box.minY : box.minX
      let tolerance = max(1, Int(min(12, min(box.width, box.height) * 0.08) * scale))
      let boundaries = max(1, edge - tolerance)...min(limit - 1, edge + tolerance)
      var count = 0
      for step in 2...6 {
        let j = pixel(start + span * CGFloat(step) / 8, horizontal: !horizontal)
        guard j < (horizontal ? height : width) else { continue }
        if boundaries.contains(where: { isEdge($0, at: j, horizontal: horizontal, minimum: 48) }) {
          count += 1
        }
      }
      return count >= 3
    }
    return side(box.minX, horizontal: true) && side(box.maxX, horizontal: true)
      && side(box.minY, horizontal: false) && side(box.maxY, horizontal: false)
  }

  /// Favor the outside of an image over strong but isolated interior texture.
  private func outerEdge(_ origin: Int, cross: Int, horizontal: Bool, direction: Int) -> Int? {
    let limit = horizontal ? width : height
    let across = horizontal ? height : width
    let radius = max(2, Int(3 * scale))
    let lo = max(0, cross - radius)
    let hi = min(across - 1, cross + radius)
    guard hi - lo >= 2 else { return nil }
    // A curve can cross adjacent scanlines at different pixels. Keep one
    // vote per line within a short band and use the median transition.
    var positions = [Int](repeating: -1, count: hi - lo + 1)
    for distance in 0...min(limit, Int(1200 * scale)) {
      let edge = origin + direction * distance
      let outer = direction < 0 ? edge - 1 : edge
      let far = outer + direction * 2
      guard edge > 0, edge < limit, far >= 0, far < limit else { break }
      var count = 0
      for j in lo...hi {
        let k = j - lo
        if positions[k] >= 0, abs(positions[k] - edge) > radius { positions[k] = -1 }
        if isEdge(edge, at: j, horizontal: horizontal, minimum: 48),
          difference(outer, far, at: j, horizontal: horizontal) < 48
        {
          positions[k] = edge
        }
        if positions[k] >= 0 { count += 1 }
      }
      if count * 2 >= positions.count {
        let votes = positions.filter { $0 >= 0 }.sorted()
        return votes[votes.count / 2]
      }
    }
    return nil
  }
}
