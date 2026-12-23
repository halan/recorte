import AppKit
import Capture

extension GapMeasurement {
  func size(at scale: CGFloat) -> CGSize {
    CGSize(
      width: CGFloat(horizontal?.length ?? 0) / scale,
      height: CGFloat(vertical?.length ?? 0) / scale)
  }
}

extension RegionView {
  func pointValue(_ value: CGFloat) -> String {
    if value == value.rounded() { return String(Int(value)) }
    return Double(value).formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
  }

  func lengthLabel(pixels: Int) -> String {
    RulerFormat.current.label(CGSize(width: CGFloat(pixels) / scale, height: 0), scale: scale)
  }

  func measurementLabel(_ distances: GapMeasurement) -> String? {
    let label = RulerFormat.current.label(distances.size(at: scale), scale: scale)
    if label.isEmpty { return nil }
    return (distances.horizontal == nil ? "↕  " : distances.vertical == nil ? "↔  " : "") + label
  }

  func drawMeasurement(_ distances: GapMeasurement, at point: CGPoint, avoiding captions: [CGRect]) {
    NSGraphicsContext.saveGraphicsState()
    let visible = NSBezierPath(rect: bounds)
    visible.windingRule = .evenOdd
    for caption in captions { visible.appendRect(caption) }
    visible.addClip()
    for horizontal in [true, false] {
      if case .distance(let rect) = RulerMark.held(
        distances, horizontal: horizontal, at: point, scale: scale)
      {
        RulerRendering.drawSpan(rect, color: rulerInk(at: point))
      }
    }
    NSGraphicsContext.restoreGraphicsState()
    if let text = measurementLabel(distances) {
      let label = RulerLabel(text)
      let rect = hoverPlacement.frame(at: point, size: label.size, in: bounds, avoiding: captions)
      label.draw(in: rect)
    }
  }

  /// Show both the hand-drawn bounds and the pending selection until mouse-up.
  func drawProposal() {
    guard let proposal else { return }
    if proposal.changed {
      let raw = NSBezierPath(rect: proposal.raw)
      raw.setLineDash([4, 4], count: 2, phase: 0)
      NSColor.black.withAlphaComponent(0.45).setStroke()
      raw.lineWidth = 2.5
      raw.stroke()
      NSColor.white.setStroke()
      raw.lineWidth = 1
      raw.stroke()
      let target = NSBezierPath(rect: proposal.box)
      NSColor.black.withAlphaComponent(0.5).setStroke()
      target.lineWidth = 3
      target.stroke()
      (ruler ? rulerInk(at: box.origin) : NSColor.systemMint).setStroke()
      target.lineWidth = 1.5
      target.stroke()
    }
    if let guide = proposal.group, let mx = proposal.x.margin, let my = proposal.y.margin {
      let padding = NSBezierPath(rect: box)
      padding.appendRect(guide.content)
      padding.windingRule = .evenOdd
      NSColor.systemMint.withAlphaComponent(0.20).setFill()
      padding.fill()
      let inside = NSBezierPath(rect: guide.content)
      inside.setLineDash([3, 4], count: 2, phase: 0)
      NSColor.systemTeal.withAlphaComponent(0.80).setStroke()
      inside.stroke()
      let reading =
        mx == my ? "✓  " + lengthLabel(pixels: mx) + "  × 4" : "↔  \(mx) px    ↕  \(my) px"
      var label = "\(pointValue(box.width)) × \(pointValue(box.height)) pt     " + reading
      if let margin = guide.suggestedMargin {
        label +=
          "     E  " + (guide.equalized ? L("Restore margins") : L("Equalize to %ld px", margin))
      }
      let above = bounds.maxY - box.maxY >= box.minY
      badge(label, at: CGPoint(x: box.midX, y: above ? box.maxY + 28 : box.minY - 28))
      return
    }
    func indicator(_ side: AxisSelection, vertical: Bool) {
      guard let margin = side.margin else { return }
      let text: String
      if let room = side.insufficientSpace {
        text = L("Manual cut · %ld px free · %ld px needed", room, margin)
      } else if side.mirrored {
        text = "\(margin) px " + (vertical ? "↕" : "↔") + " \(margin) px"
      } else {
        text = L("%ld px margin", margin)
      }
      var center = CGPoint(x: box.midX, y: box.midY)
      if vertical {
        center.x = box.minX > 215 ? box.minX - 106 : box.maxX + 106
      } else {
        center.y = box.maxY < bounds.maxY - 84 ? box.maxY + 28 : box.minY - 28
      }
      badge(text, at: center)
    }
    indicator(proposal.x, vertical: false)
    indicator(proposal.y, vertical: true)
  }
}

/// Stabilize only the label quadrant. The ruler always samples the current pixel.
struct RulerHoverPlacement {
  private var anchor: CGPoint?
  private var preferRight = true
  private var preferBelow = true

  mutating func frame(
    at point: CGPoint, size: CGSize, in bounds: CGRect, avoiding captions: [CGRect]
  ) -> CGRect {
    if anchor.map({ abs($0.x - point.x) > 20 || abs($0.y - point.y) > 20 }) ?? true {
      anchor = point
      preferRight = point.x + size.width + 80 < bounds.maxX
      preferBelow = point.y - size.height - 80 > bounds.minY
    }
    let right = point.x + 11
    let left = point.x - 12 - size.width
    let below = point.y - 11 - size.height
    let above = point.y + 10
    var best = CGRect(origin: bounds.origin, size: size)
    var leastOverlap = CGFloat.infinity
    for x in preferRight ? [right, left] : [left, right] {
      for y in preferBelow ? [below, above] : [above, below] {
        let candidate = CGRect(x: x, y: y, width: size.width, height: size.height)
        guard bounds.contains(candidate) else { continue }
        let overlap = captions.reduce(CGFloat.zero) { total, caption in
          let area = caption.insetBy(dx: -2, dy: -2).intersection(candidate)
          return total + area.width * area.height
        }
        if overlap == 0 { return candidate }
        if overlap < leastOverlap {
          best = candidate
          leastOverlap = overlap
        }
      }
    }
    return best
  }
}
