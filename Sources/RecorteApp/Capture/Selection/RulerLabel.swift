import AppKit

/// Keep live and exported dimensions in sync, including the space needed for Retina units.
struct RulerLabel {
  private let text: NSAttributedString
  let size: CGSize
  private let fill: NSColor

  init(_ string: String, compact: Bool = false) {
    let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let strong = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    let opaque = strong || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    let height: CGFloat = compact ? 17 : 24
    fill = NSColor(white: dark ? 0.15 : 0.94, alpha: opaque ? 1 : 0.92)
    text = NSAttributedString(
      string: string,
      attributes: [
        .font: NSFont.systemFont(ofSize: compact ? 10 : 12, weight: .medium),
        .foregroundColor: dark ? NSColor.white : NSColor.black,
      ])
    size = CGSize(width: max(height, ceil(text.size().width) + (compact ? 3 : 8)), height: height)
  }

  func draw(in frame: CGRect) {
    let radius = size.height / 2
    let path = NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius)
    fill.setFill()
    path.fill()
    NSColor.black.withAlphaComponent(0.2).setStroke()
    path.lineWidth = 0.5
    path.stroke()
    let extent = text.size()
    text.draw(at: CGPoint(x: frame.midX - extent.width / 2, y: frame.midY - extent.height / 2))
  }

  func distanceCenter(in rect: CGRect) -> CGPoint {
    var center = CGPoint(x: rect.midX, y: rect.midY)
    if rect.width > 0 {
      if rect.width < size.width + 10 { center.y -= size.height / 2 + 10 }
    } else if rect.height < size.height + 10 {
      center.x += size.width / 2 + 10
    }
    return center
  }
}
