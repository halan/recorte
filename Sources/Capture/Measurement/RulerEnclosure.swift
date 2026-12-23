import CoreGraphics

/// Follow one continuous stroke. A diagonal drag, a backtrack or a small
/// correction near the anchor must keep ordinary rectangular selection.
package struct RulerLoop {
  private var samples = [CGPoint]()
  private var extent = CGRect.null
  package init() {}

  package mutating func append(_ point: CGPoint) {
    if let last = samples.last, hypot(last.x - point.x, last.y - point.y) < 2 { return }
    if samples.count == 512 {
      samples = stride(from: 0, to: samples.count, by: 2).map { samples[$0] }
    }
    samples.append(point)
    extent = extent.union(CGRect(origin: point, size: .zero))
  }

  /// Test the object against the stroke as well as its bounding rectangle.
  /// A rounded object can have empty corners outside the stroke.
  package func surrounds(_ box: CGRect) -> Bool {
    guard let first = samples.first else { return false }
    let path = CGMutablePath()
    path.move(to: first)
    path.addLines(between: samples)
    path.closeSubpath()
    return [
      CGPoint(x: box.midX, y: box.midY), CGPoint(x: box.minX, y: box.midY),
      CGPoint(x: box.maxX, y: box.midY), CGPoint(x: box.midX, y: box.minY),
      CGPoint(x: box.midX, y: box.maxY),
    ].allSatisfy { path.contains($0) }
  }

  package func enclosure(endingAt end: CGPoint) -> CGRect? {
    guard let start = samples.first, samples.count >= 7,
      min(extent.width, extent.height) >= 16,
      hypot(start.x - end.x, start.y - end.y) <= min(40, 0.28 * min(extent.width, extent.height))
    else { return nil }
    // Signed area cancels a backtrack. Require one reasonably complete loop.
    var previous = start
    var twiceArea: CGFloat = 0
    for point in samples.dropFirst() {
      twiceArea +=
        (previous.x - start.x) * (point.y - start.y)
        - (previous.y - start.y) * (point.x - start.x)
      previous = point
    }
    let ratio = abs(twiceArea) / (2 * extent.width * extent.height)
    guard (0.45...1.05).contains(ratio) else { return nil }
    return extent
  }
}

extension EdgeMap {
  /// On a flat surface, the user's enclosing stroke supplies the search bounds.
  /// Only accept a single uninterrupted silhouette on both axes. Otherwise
  /// preserve the normal short-range edge and ambiguity rules.
  package func enclosedObject(from start: CGPoint, to end: CGPoint) -> SelectionPreview? {
    let ax = pixel(start.x, horizontal: true)
    let bx = pixel(end.x, horizontal: true)
    let ay = pixel(start.y, horizontal: false)
    let by = pixel(end.y, horizontal: false)
    let xs = min(ax, bx)..<max(ax, bx)
    let ys = min(ay, by)..<max(ay, by)
    let minimum = max(6, Int(8 * scale))
    guard xs.count >= minimum + 2, ys.count >= minimum + 2 else { return nil }
    func blank(_ line: Int, horizontal: Bool) -> Bool {
      isBackdrop(
        line, horizontal: horizontal, across: horizontal ? ys : xs,
        reference: (xs.lowerBound, ys.lowerBound), tolerance: rulerTolerance ?? 13,
        perChannel: true)
    }
    guard blank(xs.lowerBound, horizontal: true), blank(xs.upperBound - 1, horizontal: true),
      blank(ys.lowerBound, horizontal: false), blank(ys.upperBound - 1, horizontal: false)
    else { return nil }

    func projection(_ range: Range<Int>, horizontal: Bool, forward: Bool) -> AxisSelection? {
      var first: Int?
      var last = 0
      for i in range where !blank(i, horizontal: horizontal) {
        if first == nil { first = i } else if last != i { return nil }
        last = i + 1
      }
      guard let first, last - first >= minimum else { return nil }
      let a = forward ? first : last
      let b = forward ? last : first
      return AxisSelection(first: a, last: b, firstEdge: a, lastEdge: b)
    }
    guard let y = projection(ys, horizontal: false, forward: ay < by),
      let x = projection(xs, horizontal: true, forward: ax < bx)
    else { return nil }
    let raw = CGRect(
      x: points(xs.lowerBound), y: points(ys.lowerBound),
      width: points(xs.count), height: points(ys.count))
    let box = CGRect(
      x: points(min(x.first, x.last)), y: points(min(y.first, y.last)),
      width: points(abs(x.last - x.first)), height: points(abs(y.last - y.first)))
    return SelectionPreview(raw: raw, box: box, x: x, y: y)
  }
}
