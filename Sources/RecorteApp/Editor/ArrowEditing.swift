import AppKit
import ImageEditing

extension Mark {
  private var normal: CGPoint {
    let length = max(0.01, hypot(b.x - a.x, b.y - a.y))
    return CGPoint(x: -(b.y - a.y) / length, y: (b.x - a.x) / length)
  }
  var curvature: CGFloat { bend.x * normal.x + bend.y * normal.y }
  mutating func setBend(_ distance: CGFloat) {
    bend = CGPoint(x: normal.x * distance, y: normal.y * distance)
  }

  func arrow(_ base: CGFloat) -> ArrowShape {
    ArrowShape(
      tail: a, tip: b, bend: bend, style: style, width: base * weight * 2,
      doubleEnded: doubleEnded)
  }

  func drawArrow(_ base: CGFloat, selectedAt zoom: CGFloat? = nil) {
    guard let ctx = NSGraphicsContext.current?.cgContext else { return }
    let shape = arrow(base)
    let path = shape.outline
    ctx.saveGState()
    defer { ctx.restoreGState() }
    if let zoom {
      ctx.addPath(path)
      ctx.setLineWidth(7 / zoom)
      ctx.setStrokeColor(NSColor.systemBlue.withAlphaComponent(0.28).cgColor)
      ctx.setLineJoin(.round)
      ctx.strokePath()
    }
    if arrowShadow {
      ctx.setShadow(
        offset: CGSize(width: 0, height: -1), blur: base * 1.5,
        color: NSColor.black.withAlphaComponent(0.15).cgColor)
    }
    ctx.addPath(path)
    ctx.setFillColor(color.cgColor)
    ctx.fillPath()
    guard let zoom else { return }
    for grip in shape.grips {
      let center = shape.point(grip)
      let radius = (grip == .bend ? 6 : 7) / zoom
      let circle = CGRect(
        x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
      ctx.setFillColor((grip == .bend ? NSColor.systemPink : NSColor.systemBlue).cgColor)
      ctx.setStrokeColor(NSColor.white.cgColor)
      ctx.setLineWidth(2 / zoom)
      ctx.addEllipse(in: circle)
      ctx.drawPath(using: .fillStroke)
    }
  }
}

extension Canvas {
  var arrowIndex: Int? {
    guard let selected, marks.indices.contains(selected), marks[selected].tool == .arrow else {
      return nil
    }
    return selected
  }
  var baseStroke: CGFloat { max(3, source.size.width / 320) }

  func arrowGrip(at point: CGPoint) -> ArrowGrip? {
    guard let i = arrowIndex else { return nil }
    let shape = marks[i].arrow(baseStroke)
    func distance(_ grip: ArrowGrip) -> CGFloat {
      let p = shape.point(grip)
      return hypot(p.x - point.x, p.y - point.y) * zoom
    }
    return shape.grips.filter { distance($0) <= 10 }.min { distance($0) < distance($1) }
  }

  func updateArrow(_ change: (inout Mark) -> Void) {
    guard let i = arrowIndex else { return }
    checkpoint()
    change(&marks[i])
    needsDisplay = true
  }
}

func arrowIcon(_ style: AnnotationStyle) -> NSImage {
  let icon = NSImage(size: CGSize(width: 20, height: 18), flipped: false) { _ in
    guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
    let shape = ArrowShape(
      tail: CGPoint(x: 17, y: 15), tip: CGPoint(x: 3, y: 3),
      style: style, width: 1.35)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.addPath(shape.outline)
    ctx.fillPath()
    return true
  }
  icon.isTemplate = true
  return icon
}
