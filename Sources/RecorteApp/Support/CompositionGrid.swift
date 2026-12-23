import AppKit

/// View-only composition aids shared by the editor and the frozen ruler.
/// Coordinates stay in display points so strokes do not grow with image zoom.
enum CompositionGrid: Int, CaseIterable {
  case off, thirds, golden, spiral, center, squares, diagonals

  var next: Self { Self(rawValue: rawValue + 1) ?? .off }

  var title: String {
    switch self {
    case .off: return L("None")
    case .thirds: return L("Rule of thirds")
    case .golden: return L("Golden ratio")
    case .spiral: return L("Golden spiral")
    case .center: return L("Center lines")
    case .squares: return L("Square grid")
    case .diagonals: return L("Diagonals")
    }
  }

  var divisions: [CGFloat] {
    switch self {
    case .center: return [0.5]
    case .thirds: return [1 / 3, 2 / 3]
    case .golden:
      let major = (sqrt(CGFloat(5)) - 1) / 2
      return [1 - major, major]
    default: return []
    }
  }

  func path(in rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    guard rect.width >= 4, rect.height >= 4 else { return path }
    func line(_ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat) {
      path.move(to: CGPoint(x: x, y: y))
      path.addLine(to: CGPoint(x: u, y: v))
    }
    func vertical(_ x: CGFloat) { line(x, rect.minY, x, rect.maxY) }
    func horizontal(_ y: CGFloat) { line(rect.minX, y, rect.maxX, y) }
    switch self {
    case .off: break
    case .center, .thirds, .golden:
      for f in divisions {
        vertical(rect.minX + f * rect.width)
        horizontal(rect.minY + f * rect.height)
      }
    case .squares:
      let step = max(16, min(rect.width, rect.height) / 8)
      for x in stride(from: rect.midX, to: rect.maxX - 0.5, by: step) {
        vertical(x)
        if x != rect.midX { vertical(2 * rect.midX - x) }
      }
      for y in stride(from: rect.midY, to: rect.maxY - 0.5, by: step) {
        horizontal(y)
        if y != rect.midY { horizontal(2 * rect.midY - y) }
      }
    case .diagonals:
      line(rect.minX, rect.minY, rect.maxX, rect.maxY)
      line(rect.minX, rect.maxY, rect.maxX, rect.minY)
    case .spiral:
      // A true logarithmic spiral shrinks by phi each quarter turn. Fit its
      // bounding box uniformly rather than stretching it to the image ratio.
      let phi = (1 + sqrt(CGFloat(5))) / 2
      let curve = CGMutablePath()
      for i in 0...540 {
        let t = CGFloat(i) * .pi / 90
        let r = pow(phi, -t * 2 / .pi)
        let angle = t + atan(log(phi) * 2 / .pi) + (rect.height > rect.width ? .pi / 2 : 0)
        let point = CGPoint(x: r * cos(angle), y: r * sin(angle))
        if i == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
      }
      let box = curve.boundingBox
      let ratio = min(rect.width / box.width, rect.height / box.height)
      let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
        .scaledBy(x: ratio, y: ratio).translatedBy(x: -box.midX, y: -box.midY)
      path.addPath(curve, transform: transform)
    }
    return path
  }

  func draw(in frame: CGRect) {
    guard self != .off, !frame.isEmpty, let context = NSGraphicsContext.current?.cgContext else {
      return
    }
    let lines = path(in: frame)
    context.saveGState()
    defer { context.restoreGState() }
    context.clip(to: frame)
    let gold = self == .golden || self == .spiral
    context.addPath(lines)
    context.setStrokeColor(NSColor.black.withAlphaComponent(0.42).cgColor)
    context.setLineWidth(gold ? 2.5 : 2)
    context.strokePath()
    context.addPath(lines)
    context.setStrokeColor(
      (gold
        ? NSColor(srgbRed: 1, green: 0.81, blue: 0.3, alpha: 0.98)
        : NSColor.white.withAlphaComponent(self == .squares ? 0.68 : 0.93)).cgColor)
    context.setLineWidth(gold ? 1.25 : 0.9)
    context.strokePath()
  }
}
