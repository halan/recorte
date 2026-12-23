import CoreGraphics

package enum SelectionGrip: CaseIterable {
  case bottomLeft, bottomRight, topLeft, topRight, left, right, top, bottom

  package func point(in r: CGRect) -> CGPoint {
    switch self {
    case .bottomLeft: return CGPoint(x: r.minX, y: r.minY)
    case .bottomRight: return CGPoint(x: r.maxX, y: r.minY)
    case .topLeft: return CGPoint(x: r.minX, y: r.maxY)
    case .topRight: return CGPoint(x: r.maxX, y: r.maxY)
    case .left: return CGPoint(x: r.minX, y: r.midY)
    case .right: return CGPoint(x: r.maxX, y: r.midY)
    case .top: return CGPoint(x: r.midX, y: r.maxY)
    case .bottom: return CGPoint(x: r.midX, y: r.minY)
    }
  }

  package func resize(_ r: CGRect, by delta: CGPoint, in bounds: CGRect) -> CGRect {
    let anchor = point(in: r)
    var x = r.minX
    var y = r.minY
    var right = r.maxX
    var top = r.maxY
    if anchor.x == x { x = min(right - 3, max(bounds.minX, x + delta.x)) }
    if anchor.x == right { right = max(x + 3, min(bounds.maxX, right + delta.x)) }
    if anchor.y == y { y = min(top - 3, max(bounds.minY, y + delta.y)) }
    if anchor.y == top { top = max(y + 3, min(bounds.maxY, top + delta.y)) }
    return CGRect(x: x, y: y, width: right - x, height: top - y)
  }
}

extension SelectionGrip {
  package func constrainedResize(_ r: CGRect, by delta: CGPoint, ratio: CGFloat, in bounds: CGRect)
    -> CGRect
  {
    let p = point(in: r)
    let anchor = CGPoint(x: 2 * r.midX - p.x, y: 2 * r.midY - p.y)
    let target = resize(r, by: delta, in: bounds)
    let dx = p.x == r.midX ? 0 : (p.x > r.midX ? 1 : -1)
    let dy = p.y == r.midY ? 0 : (p.y > r.midY ? 1 : -1)
    let result = proportionalBox(
      target, ratio: ratio, anchor: anchor,
      xDirection: CGFloat(dx), yDirection: CGFloat(dy), bounds: bounds)
    return result.width >= 3 && result.height >= 3 ? result : r
  }
}
