import AppKit
import ImageEditing
import MacAdapters

struct Mark: Codable, Equatable {
  var id = UUID()
  var tool: AnnotationTool
  var a, b: CGPoint
  @ProjectBitmap var effect: NSImage? = nil
  @ProjectInk var color = NSColor.systemRed
  var points = [CGPoint]()
  var text = ""
  var weight: CGFloat = 1
  var style = AnnotationStyle.standard
  var bend = CGPoint.zero
  var arrowShadow = true
  var doubleEnded = false
  var fill = ShapeAppearance()
  var smooth = false
  var markerMode = MarkerMode.freehand
  var textRegions: [CGRect] = []
  var onDarkPaper = false
  var filterLevel: CGFloat?
  var sampleOrigin = CGPoint.zero
  var replacesPixels = false
  var areaCopy: AreaCopy?
  var findingID: UUID?
  var sensitive = false
  var relatedText: [CGRect] = []
  var extent: CGRect {
    if !textRegions.isEmpty { return textRegions.reduce(CGRect.null) { $0.union($1) } }
    var r = CGRect(origin: a, size: .zero).union(CGRect(origin: b, size: .zero))
    for pt in points { r = r.union(CGRect(origin: pt, size: .zero)) }
    return r
  }
  mutating func translate(_ dx: CGFloat, _ dy: CGFloat) {
    func move(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + dx, y: p.y + dy) }
    a = move(a)
    b = move(b)
    points = points.map(move)
    textRegions = textRegions.map { $0.offsetBy(dx: dx, dy: dy) }
  }
  var shapePath: NSBezierPath {
    tool == .ellipse ? NSBezierPath(ovalIn: extent) : NSBezierPath(rect: extent)
  }
  var hasFilteredFill: Bool { tool.group == .rectangle && fill.style.isFilter }

  func labelFont(_ width: CGFloat) -> NSFont {
    style == .monospacedText && tool == .text
      ? NSFont.monospacedSystemFont(ofSize: width * 6, weight: .bold)
      : NSFont.boldSystemFont(ofSize: width * 6)
  }
  func draw(_ base: CGFloat) {
    let width = base * weight
    let box = NSRect(
      x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    color.set()
    let p = NSBezierPath()
    p.lineWidth = width
    p.lineCapStyle = .round
    switch tool {
    case .arrow: drawArrow(base)
    case .rectangle, .ellipse:
      let path = shapePath
      path.lineWidth = width
      if fill.style == .outline { path.stroke() } else { path.fill() }
    case .highlight:
      color.withAlphaComponent(0.35).setFill()
      box.fill()
    case .copyArea: break  // The selection is a transient canvas overlay.
    case .image:
      effect?.draw(in: box, from: .zero, operation: replacesPixels ? .copy : .sourceOver, fraction: 1)
    case .highlighter:
      guard let context = NSGraphicsContext.current?.cgContext else { return }
      MarkerRenderer.draw(
        in: context, color: color.cgColor, dark: onDarkPaper, regions: textRegions,
        points: [a] + points + [b], width: width, weight: weight)
    case .draw:
      p.lineJoinStyle = .round
      p.move(to: a)
      if smooth, let ctx = NSGraphicsContext.current?.cgContext {
        let path = CGMutablePath()
        path.move(to: a)
        for (current, next) in zip(points, points.dropFirst() + [b]) {
          path.addQuadCurve(
            to: CGPoint(x: (current.x + next.x) / 2, y: (current.y + next.y) / 2), control: current)
        }
        path.addLine(to: b)
        ctx.saveGState()
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.restoreGState()
        return
      }
      for pt in points { p.line(to: pt) }
      p.line(to: b)
      p.stroke()
    case .line:
      p.move(to: a)
      p.line(to: b)
      p.stroke()
    case .counter, .text:
      let font = labelFont(width)
      let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: tool == .counter || style == .boxedText ? NSColor.white : color,
      ]
      let size = (text as NSString).size(withAttributes: attrs)
      if tool == .text && style == .boxedText {
        NSBezierPath(
          roundedRect: CGRect(
            x: a.x, y: a.y - size.height / 2, width: size.width, height: size.height
          ).insetBy(dx: -width * 2, dy: -width), xRadius: width * 2, yRadius: width * 2
        ).fill()
      }
      if tool == .counter {
        let r = max(size.width, size.height) / 2 + width
        NSBezierPath(ovalIn: NSRect(x: a.x - r, y: a.y - r, width: 2 * r, height: 2 * r)).fill()
      }
      (text as NSString).draw(
        at: CGPoint(x: tool == .counter ? a.x - size.width / 2 : a.x, y: a.y - size.height / 2),
        withAttributes: attrs)
    case .pixelate, .blur:
      // A moved mask may extend beyond its cached image after a canvas expansion.
      // Transparent or missing samples must not expose the unfiltered pixels.
      NSColor.black.setFill()
      box.fill()
      if let effect {
        NSGraphicsContext.saveGraphicsState()
        box.clip()
        effect.draw(in: NSRect(origin: sampleOrigin, size: effect.size))
        NSGraphicsContext.restoreGraphicsState()
      }
    case .blackout:
      NSColor.black.setFill()
      box.fill()
    case .spotlight:
      let dim = NSBezierPath(rect: NSRect(x: 0, y: 0, width: 100000, height: 100000))
      dim.appendRect(box)
      dim.windingRule = .evenOdd
      NSColor.black.withAlphaComponent(0.58).setFill()
      dim.fill()
    case .crop:
      NSColor.controlAccentColor.setStroke()
      p.appendRect(box)
      p.stroke()
    case .select: break
    }
  }
}
