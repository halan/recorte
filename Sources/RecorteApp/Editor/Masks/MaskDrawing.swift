import AppKit
import Capture

extension Canvas {
  /// Draw editor affordances separately. The PNG renderer only calls paint().
  func drawMaskOverlay() {
    guard tool.isMask || !masks.selection.isEmpty else { return }
    let unit = 1 / zoom
    func outline(_ box: CGRect, color: NSColor, dotted: Bool, fill: Bool = false) {
      let path = NSBezierPath(rect: box)
      if fill {
        color.withAlphaComponent(0.14).setFill()
        path.fill()
      }
      if dotted { path.setLineDash([4 * unit, 3 * unit], count: 2, phase: 0) }
      NSColor.black.withAlphaComponent(0.32).setStroke()
      path.lineWidth = 3 * unit
      path.stroke()
      color.setStroke()
      path.lineWidth = 1.5 * unit
      path.stroke()
    }
    if let review = (window as? Editor)?.state.privacy {
      for (offset, item) in review.findings.enumerated() {
        let rect = review.box(item)
        let checked = review.index(item) != nil
        if !checked { outline(rect, color: .systemOrange, dotted: true) }
        let badge = CGRect(
          x: max(0, rect.minX - 22 * unit), y: rect.midY - 9 * unit,
          width: 18 * unit, height: 18 * unit)
        (checked ? NSColor.systemBlue : .systemOrange).setFill()
        NSBezierPath(ovalIn: badge).fill()
        let text = String(offset + 1) as NSString
        let attributes: [NSAttributedString.Key: Any] = [
          .font: NSFont.boldSystemFont(ofSize: (offset < 99 ? 11 : 8) * unit),
          .foregroundColor: NSColor.white,
        ]
        let size = text.size(withAttributes: attributes)
        text.draw(
          at: CGPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2),
          withAttributes: attributes)
      }
    }
    if let hit = masks.target {
      outline(hit.box, color: .systemMint, dotted: false, fill: true)
    }
    if let manual = masks.manual {
      if let preview = masks.proposal, preview.changed {
        outline(manual, color: .white, dotted: true)
      }
      outline(masks.proposal?.box ?? manual, color: .systemMint, dotted: false, fill: true)
    }
    for box in masks.matches { outline(box, color: .systemOrange, dotted: true, fill: true) }
    let selection = selectedMasks
    for i in selection {
      let box = marks[i].extent
      outline(box, color: .controlAccentColor, dotted: false)
      guard selection.count == 1 else { continue }
      for grip in SelectionGrip.allCases {
        let p = grip.point(in: box)
        if (p.x == box.midX || p.y == box.midY) && min(box.width, box.height) < 20 * unit {
          continue
        }
        let dot = NSBezierPath(
          ovalIn: CGRect(x: p.x - 3 * unit, y: p.y - 3 * unit, width: 6 * unit, height: 6 * unit))
        NSColor.white.setFill()
        dot.fill()
        dot.lineWidth = 1.2 * unit
        NSColor.controlAccentColor.setStroke()
        dot.stroke()
      }
    }
  }
}
