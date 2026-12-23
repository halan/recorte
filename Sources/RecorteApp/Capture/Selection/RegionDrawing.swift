import Capture
import SwiftUI

extension RegionView {
  var scale: CGFloat {
    snapshot.map { CGFloat($0.width) / bounds.width } ?? window?.backingScaleFactor ?? 1
  }
  func px(_ length: CGFloat) -> String { String(Int((length * scale).rounded())) }
  var dimensions: String {
    if ruler {
      return RulerFormat.current.label(box.size, scale: scale) + "   ↗ "
        + lengthLabel(pixels: Int((hypot(box.width, box.height) * scale).rounded()))
    }
    let size = "\(px(box.width)) × \(px(box.height)) px"
    let points = scale > 1 ? "  ·  \(pointValue(box.width)) × \(pointValue(box.height)) pt" : ""
    return size + points + "   ↗ \(px(hypot(box.width, box.height))) px"
  }
  private func drawRuler() {
    let area = cropping && !box.isEmpty ? box : bounds
    let target = (cropping || dragging) && !box.isEmpty ? box : bounds
    grid.draw(in: target)
    let marks = rendering(displayedBoard, in: area)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: area).addClip()
    let captions = marks.draw()
    NSGraphicsContext.restoreGraphicsState()
    if cropping {
      let shade = NSBezierPath(rect: bounds)
      if !box.isEmpty { shade.appendRect(box) }
      shade.windingRule = .evenOdd
      NSColor.black.withAlphaComponent(0.46).setFill()
      shade.fill()
      if !box.isEmpty {
        NSColor.white.setStroke()
        NSBezierPath(rect: box).stroke()
      } else {
        badge(
          L("Drag to capture measurements   ·   ↩ Full screen   ·   Esc Back"),
          at: CGPoint(x: bounds.midX, y: bounds.maxY - 70))
      }
      if let pointer { guides(pointer) }
      return
    }
    if !dragging {
      if let pointer, showingCrosshair {
        let path = NSBezierPath()
        path.move(to: CGPoint(x: pointer.x, y: 0))
        path.line(to: CGPoint(x: pointer.x, y: bounds.height))
        path.move(to: CGPoint(x: 0, y: pointer.y))
        path.line(to: CGPoint(x: bounds.width, y: pointer.y))
        rulerInk(at: pointer).withAlphaComponent(0.7).setStroke()
        path.stroke()
      }
      if !showingCrosshair, let measurement, let pointer {
        drawMeasurement(measurement, at: pointer, avoiding: captions)
      }
      drawCleanTarget()
      guard showRulerHints || pointer == nil else { return }
      badge(
        L("H/V Hold   ·   ⇧H/V Guide   ·   ⌘S Capture") + "   ·   ⇧G "
          + (grid == .off ? L("Composition grid") : grid.title) + "   ·   T ± "
          + String(RulerPreferences.threshold(tolerance)),
        at: CGPoint(x: bounds.midX, y: bounds.minY + 35))
      return
    }
    guard box.width > 0 || box.height > 0 else { return }
    if box.isEmpty {
      marks.drawDistance(box)
      return
    }
    if !board.marks.isEmpty {
      marks.drawObject(box)
      return
    }
    var labels = [(String, CGPoint)]()
    let lines = NSBezierPath()
    let x = box.midX
    let y = box.midY
    func margin(_ a: CGPoint, _ b: CGPoint) {
      lines.move(to: a)
      lines.line(to: b)
      let length = hypot(b.x - a.x, b.y - a.y)
      if length > 0 {
        var center = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        if a.y == b.y && length < 90 { center.y += 28 }
        labels.append((lengthLabel(pixels: Int((length * scale).rounded())), center))
      }
    }
    margin(CGPoint(x: 0, y: y), CGPoint(x: box.minX, y: y))
    margin(CGPoint(x: bounds.width, y: y), CGPoint(x: box.maxX, y: y))
    margin(CGPoint(x: x, y: 0), CGPoint(x: x, y: box.minY))
    margin(CGPoint(x: x, y: bounds.height), CGPoint(x: x, y: box.maxY))
    rulerInk(at: box.origin).setStroke()
    lines.setLineDash([4, 3], count: 2, phase: 0)
    lines.stroke()
    rulerInk(at: box.origin).withAlphaComponent(0.13).setFill()
    box.fill()
    let outline = NSBezierPath(rect: box)
    outline.lineWidth = 2
    outline.stroke()
    for (text, point) in labels { badge(text, at: point) }
    let labelY =
      bounds.height - box.maxY >= 100 ? box.maxY + 24 : (box.minY >= 100 ? box.minY - 24 : box.midY)
    badge(dimensions, at: CGPoint(x: x, y: labelY))
  }
  func guides(_ p: CGPoint) {
    if UserDefaults.standard.bool(forKey: "guides") {
      let path = NSBezierPath()
      path.move(to: CGPoint(x: p.x, y: 0))
      path.line(to: CGPoint(x: p.x, y: bounds.height))
      path.move(to: CGPoint(x: 0, y: p.y))
      path.line(to: CGPoint(x: bounds.width, y: p.y))
      path.lineWidth = 0.5
      NSColor.white.withAlphaComponent(0.7).setStroke()
      path.stroke()
    }
    let label =
      box.isEmpty
      ? "X  \(Int(p.x))   Y  \(Int(bounds.height - p.y))"
      : "\(pointValue(box.width)) × \(pointValue(box.height)) pt"
    let right = p.x + 165 < bounds.width
    var below = p.y > 186
    if proposal?.group != nil {
      if p.y <= box.midY && p.y >= 145 { below = true }
      if p.y > box.midY && bounds.height - p.y >= 145 { below = false }
    }
    let center = CGPoint(x: p.x + (right ? 83 : -83), y: p.y + (below ? -78 : 78))
    let magnify = UserDefaults.standard.bool(forKey: "magnifier") && snapshot != nil
    if proposal?.group == nil {
      badge(label, at: CGPoint(x: center.x, y: !magnify ? p.y + (below ? -32 : 32) : center.y - 75))
    }
    guard magnify, let image = snapshot, let context = NSGraphicsContext.current?.cgContext else {
      return
    }
    let sx = CGFloat(image.width) / bounds.width
    let sy = CGFloat(image.height) / bounds.height
    let x = floor(p.x * sx)
    let y = floor((bounds.height - p.y) * sy)
    let target = CGRect(
      x: center.x - 55, y: center.y - 55,
      width: 110, height: 110)
    context.saveGState()
    context.addEllipse(in: target)
    context.clip()
    context.setFillColor(NSColor.black.cgColor)
    context.fill(target)
    context.interpolationQuality = .none
    context.draw(
      image,
      in: CGRect(
        x: target.midX - (x + 0.5) * 6, y: target.midY - (CGFloat(image.height) - y - 0.5) * 6,
        width: CGFloat(image.width) * 6, height: CGFloat(image.height) * 6))
    context.setStrokeColor(NSColor.black.withAlphaComponent(0.24).cgColor)
    context.setLineWidth(0.5)
    for d in stride(from: CGFloat(-51), through: 51, by: 6) {
      context.move(to: CGPoint(x: center.x + d, y: target.minY))
      context.addLine(to: CGPoint(x: center.x + d, y: target.maxY))
      context.move(to: CGPoint(x: target.minX, y: center.y + d))
      context.addLine(to: CGPoint(x: target.maxX, y: center.y + d))
    }
    context.strokePath()
    context.restoreGState()
    context.setStrokeColor(NSColor.white.cgColor)
    context.setLineWidth(2)
    context.strokeEllipse(in: target)
    context.setStrokeColor(NSColor.systemRed.cgColor)
    context.stroke(CGRect(x: target.midX - 3, y: target.midY - 3, width: 6, height: 6))
  }
  func drawRegion() {
    if rulerInBackground {
      rendering(board, in: bounds).draw()
      return
    }
    if freeze, let snapshot, let context = NSGraphicsContext.current?.cgContext {
      context.draw(snapshot, in: bounds)
    }
    let snapLabel =
      snapping
      ? (snapshot == nil ? L("Edges unavailable") : (suspended ? L("Snap paused") : L("Snap on")))
      : L("Snap off")
    if ruler {
      drawRuler()
      drawProposal()
      if showRulerHints || GuidedTour.shared.current == .measure || cropping
        || !snapActive || snapshot == nil
        || pointer.map(hitsSnap) == true
      {
        badge(snapLabel + "   G", at: snapPosition)
      }
      return
    }
    defer {
      if showsTimer {
        let timer = CaptureTimer()
        let value = timer.enabled ? " · " + String(timer.seconds) + " s" : ""
        badge(L("Timer") + value + "   T", at: timerPosition, active: timer.enabled)
      }
      if !choosingWindow && fixed == nil && (snapping || (box.isEmpty && !reviewing)) {
        badge(snapLabel + "   G", at: snapPosition)
      }
    }
    let shade = NSBezierPath(rect: bounds)
    if let highlighted { shade.appendRect(highlighted) } else if !box.isEmpty { shade.appendRect(box) }
    shade.windingRule = .evenOdd
    NSColor.black.withAlphaComponent(0.50).setFill()
    shade.fill()
    // WindowServer routes clicks through fully transparent pixels. Keep the
    // live suggestion clickable without tinting the frozen snapshot or export.
    let liveTarget = freeze && snapshot != nil ? nil : highlighted
    if let hitArea = choosingWindow ? box : liveTarget, !hitArea.isEmpty {
      NSColor.black.withAlphaComponent(0.01).setFill()
      hitArea.fill()
    }
    if let target = highlighted {
      let outline = NSBezierPath(rect: target.insetBy(dx: -1, dy: -1))
      NSColor.white.setStroke()
      outline.lineWidth = 4
      outline.stroke()
      NSColor.systemBlue.setStroke()
      outline.lineWidth = 2
      outline.stroke()
      let levels = smart.hasLevels ? "   ·   " + L("↑ Parent   ↓ Child") : ""
      let message = showScrollLimit ? L("Select at least 60 × 100 points to scroll.") : smartHint
      let y = target.maxY + 56 < bounds.maxY ? target.maxY + 24 : max(24, target.minY - 24)
      badge(message + levels, at: CGPoint(x: target.midX, y: y))
      return
    }
    if recordAction != nil && !reviewing && !dragging {
      let hint =
        choosingWindow
        ? (recordableWindows.isEmpty
          ? L("No windows available. Press Space to draw an area.")
          : L("Click a window to select it. Space returns to area selection."))
        : L("Drag to record an area   ·   Space for window   ·   F for full screen")
      badge(hint, at: CGPoint(x: bounds.midX, y: bounds.maxY - 76))
    }
    if reviewing {
      let path = NSBezierPath()
      let arm = min(14, box.width / 4, box.height / 4)
      for grip in SelectionGrip.allCases {
        let p = grip.point(in: box)
        if p.x == box.midX || p.y == box.midY {
          if sizeLocked || arm < 7 { continue }
          let dx: CGFloat = p.x == box.midX ? 7 : 0
          let dy: CGFloat = p.y == box.midY ? 7 : 0
          path.move(to: CGPoint(x: p.x - dx, y: p.y - dy))
          path.line(to: CGPoint(x: p.x + dx, y: p.y + dy))
        } else {
          path.move(to: CGPoint(x: p.x + (p.x == box.minX ? arm : -arm), y: p.y))
          path.line(to: p)
          path.line(to: CGPoint(x: p.x, y: p.y + (p.y == box.minY ? arm : -arm)))
        }
      }
      path.lineCapStyle = .round
      path.lineJoinStyle = .round
      NSColor.black.withAlphaComponent(0.32).setStroke()
      path.lineWidth = 5.5
      path.stroke()
      NSColor.white.setStroke()
      path.lineWidth = 4
      path.stroke()
      return
    }
    if !box.isEmpty {
      NSColor.white.setStroke()
      NSBezierPath(rect: box.insetBy(dx: -0.5, dy: -0.5)).stroke()
    }
    if let pointer, !subviews.contains(where: { !$0.isHidden && $0.frame.contains(pointer) }) {
      guides(pointer)
    }
    drawProposal()
    if box.isEmpty && recordAction == nil {
      let hint =
        scrolling
        ? L("Frame the first line and visible width   ·   Scroll after releasing")
        : (switchMode == nil
          ? L("Drag to capture   ·   Esc to cancel") : L("Drag to select   ·   Esc to cancel"))
      badge(choosingWindow ? L("Capture Window") : hint, at: CGPoint(x: bounds.midX, y: bounds.maxY - 92))
    }
  }

  func badge(_ text: String, at center: CGPoint, active: Bool = false) {
    let message = text as NSString
    let attrs: [NSAttributedString.Key: Any] = [
      .foregroundColor: NSColor.white,
      .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
    ]
    let limit = max(1, bounds.width - 32)
    let wrap = message.size(withAttributes: attrs).width > limit
    let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    let size =
      wrap
      ? message.boundingRect(
        with: CGSize(width: limit, height: .greatestFiniteMagnitude), options: options,
        attributes: attrs
      ).integral.size : message.size(withAttributes: attrs)
    let origin = CGPoint(
      x: max(14, min(bounds.width - size.width - 14, center.x - size.width / 2)),
      y: max(10, min(bounds.height - size.height - 10, center.y - size.height / 2)))
    (active ? NSColor.systemBlue : NSColor.black.withAlphaComponent(0.86)).setFill()
    NSBezierPath(
      roundedRect: NSRect(origin: origin, size: size).insetBy(dx: -12, dy: -7), xRadius: 12,
      yRadius: 12
    ).fill()
    if wrap {
      message.draw(with: CGRect(origin: origin, size: size), options: options, attributes: attrs)
    } else {
      message.draw(at: origin, withAttributes: attrs)
    }
  }
}
