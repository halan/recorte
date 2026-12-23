import Capture
import SwiftUI

struct ScrollReviewViewport: NSViewRepresentable {
  @ObservedObject var model: ScrollReviewModel
  func makeNSView(context: Context) -> ReviewScrollView { ReviewScrollView(model: model) }
  func updateNSView(_ view: ReviewScrollView, context: Context) {
    view.refresh()
  }
}

final class ReviewScrollView: NSScrollView {
  private let canvas: ScrollReviewCanvas
  private var lastJump = 0
  private var fitted: Bool?

  init(model: ScrollReviewModel) {
    canvas = ScrollReviewCanvas(model: model)
    super.init(frame: .zero)
    backgroundColor = .init(white: 0.15, alpha: 1)
    drawsBackground = true
    hasVerticalScroller = true
    hasHorizontalScroller = true
    autohidesScrollers = true
    documentView = canvas
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func layout() {
    super.layout()
    layoutImage()
  }

  func refresh() {
    canvas.invalidateOverlay()
    layoutImage()
  }

  private func layoutImage() {
    let size = contentView.bounds.size
    guard size.width > 100, size.height > 100 else { return }
    let model = canvas.model
    let outputWidth = CGFloat(model.document.width)
    let zoom =
      model.fit ? min(1, (size.width - 72) / outputWidth) : 1 / (window?.backingScaleFactor ?? 1)
    let frame = CGSize(
      width: max(size.width, outputWidth * zoom + 72),
      height: max(size.height, CGFloat(model.document.height) * zoom + 80))
    if canvas.frame.size != frame || canvas.zoom != zoom {
      canvas.zoom = zoom
      canvas.setFrameSize(frame)
      canvas.needsDisplay = true
    }
    if lastJump != model.jump || fitted != model.fit {
      lastJump = model.jump
      fitted = model.fit
      let y = canvas.y(model.selectedRow) - size.height / 2
      let x = (frame.width - size.width) / 2
      contentView.scroll(to: CGPoint(x: x, y: min(frame.height - size.height, max(0, y))))
      reflectScrolledClipView(contentView)
      window?.makeFirstResponder(canvas)
    }
  }
}

final class ScrollReviewCanvas: NSView {
  let model: ScrollReviewModel
  var zoom: CGFloat = 1
  private var pointer: CGPoint?
  private var proposed: ScrollCuts.Proposal?
  private var tracking: NSTrackingArea?
  private var tile: (range: Range<Int>, image: CGImage)?
  private var joins: [ScrollDocument.Join] = []
  private var revision = -1
  private var dragging = false
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  private var left: CGFloat { (bounds.width - CGFloat(model.document.width) * zoom) / 2 }
  private var imageBounds: CGRect {
    CGRect(
      x: left, y: y(0), width: CGFloat(model.document.width) * zoom,
      height: CGFloat(model.document.height) * zoom)
  }
  func y(_ row: Int) -> CGFloat { 40 + CGFloat(row) * zoom }
  func row(at p: CGPoint) -> Int { Int(((p.y - 40) / zoom).rounded()) }

  init(model: ScrollReviewModel) {
    self.model = model
    super.init(frame: .zero)
    joins = model.document.joins
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func invalidateOverlay() {
    if revision != model.document.revision {
      revision = model.document.revision
      joins = model.document.joins
      tile = nil
    }
    if !dragging { proposed = nil }
    needsDisplay = true
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let tracking { removeTrackingArea(tracking) }
    let area = NSTrackingArea(
      rect: .zero,
      options: [.activeInKeyWindow, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited],
      owner: self)
    addTrackingArea(area)
    tracking = area
  }

  override func resetCursorRects() {
    addCursorRect(imageBounds, cursor: model.boundary == nil ? .arrow : .crosshair)
  }

  private func preview(_ point: CGPoint, flags: NSEvent.ModifierFlags) {
    pointer = point
    guard let boundary = model.boundary, !model.exporting,
      dragging || imageBounds.insetBy(dx: -8, dy: -8).contains(point)
    else {
      proposed = nil
      needsDisplay = true
      return
    }
    proposed = model.cuts.propose(
      row(at: point), boundary: boundary,
      snapping: model.snap && !flags.contains(.option))
    needsDisplay = true
  }

  override func mouseMoved(with event: NSEvent) {
    preview(convert(event.locationInWindow, from: nil), flags: event.modifierFlags)
  }
  override func mouseExited(with event: NSEvent) {
    pointer = nil
    proposed = nil
    needsDisplay = true
  }
  override func flagsChanged(with event: NSEvent) {
    if let pointer { preview(pointer, flags: event.modifierFlags) }
  }
  override func mouseDown(with event: NSEvent) {
    window?.makeFirstResponder(self)
    let p = convert(event.locationInWindow, from: nil)
    guard !model.exporting else { return }
    if model.showJoins, p.x < left, let i = joins.firstIndex(where: { abs(y($0.row) - p.y) < 10 }) {
      model.select(.join(i))
      return
    }
    guard imageBounds.insetBy(dx: -8, dy: -8).contains(p) else { return }
    if abs(p.y - y(model.cuts.start)) < 6 {
      model.select(.start, scrolling: false)
    } else if abs(p.y - y(model.cuts.end)) < 6 {
      model.select(.end, scrolling: false)
    }
    dragging = model.boundary != nil
    preview(p, flags: event.modifierFlags)
  }
  override func mouseDragged(with event: NSEvent) {
    guard dragging else { return }
    autoscroll(with: event)
    mouseMoved(with: event)
  }
  override func mouseUp(with event: NSEvent) {
    guard dragging else { return }
    mouseMoved(with: event)
    if let proposed { model.cut(at: proposed.row) }
    dragging = false
    proposed = nil
    needsDisplay = true
  }
  override func keyDown(with event: NSEvent) {
    if event.keyCode == 125 || event.keyCode == 126 {
      if event.modifierFlags.contains(.command) {
        model.select(event.keyCode == 125 ? .end : .start)
      } else {
        let step = event.modifierFlags.contains(.shift) ? 10 : 1
        model.nudge(event.keyCode == 125 ? step : -step)
      }
      proposed = nil
      needsDisplay = true
    } else {
      super.keyDown(with: event)
    }
  }

  override func draw(_ dirtyRect: CGRect) {
    let visible = visibleRect.intersection(imageBounds)
    guard !visible.isEmpty else { return }
    let first = max(0, Int(floor((visible.minY - 40) / zoom)))
    let end = min(model.document.height, Int(ceil((visible.maxY - 40) / zoom)))
    let rows = first..<end
    if tile?.range.lowerBound ?? Int.max > first || tile?.range.upperBound ?? 0 < end {
      if let part = model.document.render(rows: rows) { tile = (rows, part) }
    }
    if let tile {
      let rect = CGRect(
        x: left, y: y(tile.range.lowerBound), width: imageBounds.width,
        height: CGFloat(tile.range.count) * zoom)
      NSImage(cgImage: tile.image, size: .zero).draw(
        in: rect, from: .zero, operation: .copy,
        fraction: 1, respectFlipped: true,
        hints: [
          .interpolation: model.fit
            ? NSImageInterpolation.high.rawValue : NSImageInterpolation.none.rawValue
        ])
    }
    let top = y(model.cuts.start)
    let bottom = y(model.cuts.end)
    NSColor.black.withAlphaComponent(0.58).setFill()
    CGRect(x: left, y: imageBounds.minY, width: imageBounds.width, height: top - imageBounds.minY)
      .fill()
    CGRect(x: left, y: bottom, width: imageBounds.width, height: imageBounds.maxY - bottom).fill()
    if model.showJoins {
      for (index, join) in joins.enumerated()
      where visible.minY <= y(join.row) && y(join.row) <= visible.maxY {
        let selected = model.focus == .join(index)
        let tint: NSColor = selected ? .systemOrange : .systemBlue
        if model.cuts.clear(at: join.row) {
          rule(y(join.row), tint: tint, dashed: true)
        } else {
          // Never draw the join indicator through a line of text.
          tint.setFill()
          CGRect(x: left - 6, y: y(join.row) - 1, width: 6, height: 2).fill()
          CGRect(x: imageBounds.maxX, y: y(join.row) - 1, width: 6, height: 2).fill()
        }
        badge("\(index + 1)", origin: CGPoint(x: left - 32, y: y(join.row) - 10), color: tint)
      }
    }
    rule(top, tint: .systemMint)
    rule(bottom, tint: .systemMint)
    guard let proposed, let point = pointer else { return }
    let target = y(proposed.row)
    var label = "\(proposed.row) px"
    var tint = NSColor.systemMint
    if let margin = proposed.margin, let room = proposed.available {
      if proposed.mirrored {
        label = "\(margin) px ↕ \(margin) px"
      } else {
        label = L("Manual cut · %ld px free · %ld px needed", room, margin)
        tint = .systemOrange
      }
    }
    rule(target, tint: tint)
    let x = point.x < visible.midX ? max(visible.minX + 6, visible.maxX - 202) : visible.minX + 6
    badge(
      label, origin: CGPoint(x: x, y: target < visible.minY + 35 ? target + 6 : target - 28),
      color: .init(white: 0.08, alpha: 0.94))
  }

  private func rule(_ y: CGFloat, tint: NSColor, dashed: Bool = false) {
    let path = NSBezierPath()
    path.move(to: CGPoint(x: left - 6, y: y))
    path.line(to: CGPoint(x: imageBounds.maxX + 6, y: y))
    if dashed { path.setLineDash([5, 4], count: 2, phase: 0) }
    path.lineWidth = dashed ? 1 : 2
    tint.setStroke()
    path.stroke()
  }

  private func badge(_ text: String, origin: CGPoint, color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [
      .foregroundColor: NSColor.white,
      .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
    ]
    let label = text as NSString
    let size = label.size(withAttributes: attributes)
    let rect = CGRect(
      x: max(0, min(origin.x, bounds.maxX - size.width - 14)), y: origin.y,
      width: size.width + 12, height: 20)
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
    label.draw(
      at: CGPoint(x: rect.minX + 6, y: rect.midY - size.height / 2), withAttributes: attributes)
  }
}
