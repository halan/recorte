import CoreGraphics

/// A path through nested regions in display points, from detail to container.
package struct SelectionTargets {
  private var path: [CGRect] = []
  private var index = 0
  private var anchor: CGPoint?
  private var pinned = false
  package init() {}

  package var current: CGRect? { path.indices.contains(index) ? path[index] : nil }
  package var hasLevels: Bool { path.count > 1 }

  package mutating func step(outward: Bool) {
    guard hasLevels else { return }
    index = min(path.count - 1, max(0, index + (outward ? 1 : -1)))
    pinned = true
  }

  package mutating func update(
    at point: CGPoint, in display: CGRect, candidates: [CGRect], containers: [CGRect] = [],
    scale: CGFloat = 1, scrolling: Bool = false
  ) {
    let stable = anchor.map { hypot(point.x - $0.x, point.y - $0.y) <= 4 } ?? false
    if pinned, stable, current?.contains(point) == true { return }
    let previous = stable ? current : nil
    if !stable { anchor = point }
    pinned = false
    path.removeAll(keepingCapacity: true)
    index = 0
    func visible(_ box: CGRect) -> CGRect? {
      let clipped = box.intersection(display)
      guard !clipped.isEmpty, scale > 0 else { return nil }
      let rect = clipped.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        .applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)).intersection(display)
      if scrolling && !Self.canScroll(rect) { return nil }
      guard rect.contains(point), rect.width >= 8, rect.height >= 8,
        rect.width * rect.height < display.width * display.height * 0.97
      else { return nil }
      return rect
    }
    let hierarchy = Self.visibleAncestors(containers, in: display).compactMap(visible)
    // A long OCR line may cross two columns. Never let it replace a real container.
    let extras = candidates.compactMap(visible).filter { rect in
      hierarchy.allSatisfy { $0.contains(rect) || rect.contains($0) }
    }
    let hits = (hierarchy + extras).sorted { $0.width * $0.height < $1.width * $1.height }
    for rect in hits {
      if let child = path.last {
        guard rect.insetBy(dx: -2, dy: -2).contains(child),
          rect.width > child.width + 3 || rect.height > child.height + 3
        else { continue }
      }
      path.append(rect)
    }
    if let previous, let match = path.firstIndex(of: previous) { index = match }
  }

  package static func canScroll(_ box: CGRect) -> Bool { box.width >= 60 && box.height >= 100 }

  /// AX reports offscreen document coordinates even inside short scroll views.
  package static func visibleAncestors(_ leafFirst: [CGRect], in bounds: CGRect) -> [CGRect] {
    var clip = bounds
    return leafFirst.reversed().map { rect in
      clip = clip.intersection(rect)
      return clip
    }.reversed()
  }

  /// Group neighboring lines within one column without retaining the recognized text.
  package static func textBlocks(_ lines: [CGRect]) -> [CGRect] {
    var groups: [(last: CGRect, box: CGRect)] = []
    for line in lines.sorted(by: { $0.maxY > $1.maxY }) {
      let neighbor = groups.lastIndex { group in
        let prior = group.last
        let gap = prior.minY - line.maxY
        let height = min(prior.height, line.height)
        return gap >= -0.25 * height && gap < height
          && abs(prior.minX - line.minX) < height * 1.5
          && max(prior.height, line.height) < height * 1.6
      }
      if let neighbor {
        groups[neighbor] = (line, groups[neighbor].box.union(line))
      } else {
        groups.append((line, line))
      }
    }
    return groups.compactMap { $0.last == $0.box ? nil : $0.box }
  }
}
