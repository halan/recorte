import CoreGraphics

/// Absolute image-space geometry with a screen-space attraction radius.
package struct ObjectAlignment {
  package struct Match {
    package let guide: CGFloat
    package let offset: CGFloat
    let anchor: Int
  }
  package private(set) var x: Match?
  package private(set) var y: Match?

  package init() {}

  package mutating func align(_ box: CGRect, to targets: [CGRect], zoom: CGFloat) -> CGPoint {
    func match(_ anchors: [CGFloat], _ targets: [[CGFloat]], _ previous: Match?) -> Match? {
      if let previous, targets.contains(where: { $0.contains(previous.guide) }) {
        let d = previous.guide - anchors[previous.anchor]
        if abs(d) * zoom <= 9 { return Match(guide: previous.guide, offset: d, anchor: previous.anchor) }
      }
      var best: Match?
      for values in targets {
        for (i, value) in anchors.enumerated() {
          for (j, guide) in values.enumerated() {
            // Align centers to centers and edges to edges. A point can meet either.
            if anchors[0] != anchors[2], values[0] != values[2], (i == 1) != (j == 1) { continue }
            let delta = guide - value
            if abs(delta) * zoom <= 6 && abs(delta) < abs(best?.offset ?? .infinity) {
              best = Match(guide: guide, offset: delta, anchor: i)
            }
          }
        }
      }
      return best
    }
    x = match([box.minX, box.midX, box.maxX], targets.map { [$0.minX, $0.midX, $0.maxX] }, x)
    y = match([box.minY, box.midY, box.maxY], targets.map { [$0.minY, $0.midY, $0.maxY] }, y)
    return CGPoint(x: x?.offset ?? 0, y: y?.offset ?? 0)
  }
}
