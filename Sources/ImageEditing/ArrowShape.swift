import CoreGraphics

package enum ArrowGrip: CaseIterable {
  case tail, tip, bend
}

/// Geometry in image coordinates. Bend is an offset from the chord midpoint,
/// so moving either endpoint leaves the user's chosen displacement intact.
package struct ArrowShape {
  package var tail: CGPoint
  package var tip: CGPoint
  package var bend: CGPoint
  package var style: AnnotationStyle
  package let width: CGFloat
  package var doubleEnded: Bool

  package init(
    tail: CGPoint, tip: CGPoint, bend: CGPoint = .zero, style: AnnotationStyle, width: CGFloat,
    doubleEnded: Bool = false
  ) {
    self.tail = tail
    self.tip = tip
    self.bend = bend
    self.style = style
    self.width = width
    self.doubleEnded = doubleEnded
  }

  private var midpoint: CGPoint { CGPoint(x: (tail.x + tip.x) / 2, y: (tail.y + tip.y) / 2) }
  private var control: CGPoint { CGPoint(x: midpoint.x + 2 * bend.x, y: midpoint.y + 2 * bend.y) }
  package var grips: [ArrowGrip] { [.tail, .tip, .bend] }

  package func point(_ grip: ArrowGrip) -> CGPoint {
    switch grip {
    case .tail: return tail
    case .tip: return tip
    case .bend: return CGPoint(x: midpoint.x + bend.x, y: midpoint.y + bend.y)
    }
  }

  package mutating func move(_ grip: ArrowGrip, to target: CGPoint, constrained: Bool = false) {
    switch grip {
    case .tail:
      tail = constrained ? AnnotationTool.arrow.constrainedEndpoint(from: tip, to: target) : target
    case .tip:
      tip = constrained ? AnnotationTool.arrow.constrainedEndpoint(from: tail, to: target) : target
    case .bend: bend = CGPoint(x: target.x - midpoint.x, y: target.y - midpoint.y)
    }
  }

  /// One filled outline for painting, selection and hit testing. The curve
  /// passes through the pink handle at t=0.5. Heads follow its end tangents.
  package var outline: CGPath {
    let path = CGMutablePath()
    let length = hypot(tip.x - tail.x, tip.y - tail.y)
    guard length > 0.01, width > 0 else { return path }
    let w = min(width, length / 5)
    if style == .openArrow {
      path.move(to: tail)
      path.addQuadCurve(to: tip, control: control)
      func head(_ end: CGPoint, fallback: CGPoint) {
        let from = end == control ? fallback : control
        let angle = atan2(end.y - from.y, end.x - from.x)
        for side in [-1.0, 1.0] {
          let a = angle + side * .pi / 4
          path.move(to: end)
          path.addLine(to: CGPoint(x: end.x - 3 * w * cos(a), y: end.y - 3 * w * sin(a)))
        }
      }
      head(tip, fallback: tail)
      if doubleEnded { head(tail, fallback: tip) }
      return path.copy(strokingWithWidth: w, lineCap: .round, lineJoin: .round, miterLimit: 1)
    }

    // Offset a quadratic centerline along its normal. Reserve length for both
    // heads before drawing the shaft, including on very short arrows.
    let tapered = style == .solidArrow
    let depth = min(length * (doubleEnded ? 0.35 : 0.48), w * (tapered ? 7 : 3.4))
    let halfHead = depth * (tapered ? 0.55 : 0.52)

    let samples = bend == .zero ? 2 : min(160, max(24, Int(length / 4)))
    func offset(_ t: CGFloat, _ distance: CGFloat) -> CGPoint {
      let dx = tip.x - tail.x, dy = tip.y - tail.y
      let vx = dx + 4 * (1 - 2 * t) * bend.x, vy = dy + 4 * (1 - 2 * t) * bend.y
      let magnitude = max(0.001, hypot(vx, vy))
      let lift = 4 * t * (1 - t)
      return CGPoint(
        x: tail.x + dx * t + lift * bend.x - distance * vy / magnitude,
        y: tail.y + dy * t + lift * bend.y + distance * vx / magnitude)
    }
    // Equal parameter intervals can be very different lengths on an asymmetric curve.
    // Find the neck of each head by its distance from that endpoint.
    func neck(fromTail: Bool) -> CGFloat {
      if bend == .zero { return depth / length }
      let origin = fromTail ? tail : tip
      var low: CGFloat = 0, high: CGFloat = 0.49
      for _ in 0..<16 {
        let fraction = (low + high) / 2
        let point = offset(fromTail ? fraction : 1 - fraction, 0)
        if hypot(point.x - origin.x, point.y - origin.y) < depth {
          low = fraction
        } else {
          high = fraction
        }
      }
      return (low + high) / 2
    }
    let start = doubleEnded ? neck(fromTail: true) : 0
    let end = 1 - neck(fromTail: false)
    func wing(_ t: CGFloat, tip: CGPoint, side: CGFloat) -> CGPoint {
      let center = offset(t, 0)
      let angle = atan2(center.y - tip.y, center.x - tip.x)
      let reach = depth * (tapered ? 1.18 : 1)
      return CGPoint(
        x: tip.x + reach * cos(angle) - side * halfHead * sin(angle),
        y: tip.y + reach * sin(angle) + side * halfHead * cos(angle))
    }
    func side(_ i: Int, _ sign: CGFloat) -> CGPoint {
      let fraction = CGFloat(i) / CGFloat(samples)
      let t = start + (end - start) * fraction
      let taper = doubleEnded ? abs(2 * fraction - 1) : fraction
      let radius = tapered ? w * (doubleEnded ? 0.45 + 0.85 * taper : 0.2 + 1.1 * taper) : w / 2
      return offset(t, radius * sign)
    }
    path.move(to: side(0, 1))
    for i in 1...samples { path.addLine(to: side(i, 1)) }
    path.addLine(to: wing(end, tip: tip, side: -1))
    path.addLine(to: tip)
    path.addLine(to: wing(end, tip: tip, side: 1))
    for i in (0...samples).reversed() { path.addLine(to: side(i, -1)) }
    if doubleEnded {
      path.addLine(to: wing(start, tip: tail, side: -1))
      path.addLine(to: tail)
      path.addLine(to: wing(start, tip: tail, side: 1))
    }
    path.closeSubpath()
    return path
  }

  package func contains(_ p: CGPoint, tolerance: CGFloat) -> Bool {
    let path = outline
    guard path.boundingBoxOfPath.insetBy(dx: -tolerance, dy: -tolerance).contains(p) else {
      return false
    }
    return path.contains(p)
      || path.copy(
        strokingWithWidth: 2 * tolerance, lineCap: .round, lineJoin: .round, miterLimit: 1
      ).contains(p)
  }
}
