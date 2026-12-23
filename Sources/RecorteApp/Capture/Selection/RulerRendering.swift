import AppKit
import Capture

/// The screen and the PNG use the same vector marks. Cursor, hover measurements,
/// tool hints and the active crop never enter the exported image.
struct RulerRendering {
  let board: RulerBoard
  let scale: CGFloat
  let bounds: CGRect
  var ink: (CGPoint) -> NSColor = { _ in
    RulerPreferences.ink("rulerPrimary", fallback: RulerPreferences.primary)
  }
  private var blue: NSColor {
    RulerPreferences.ink("rulerGuides", fallback: RulerPreferences.guides)
  }

  func composite(over source: CGImage) -> CGImage? {
    guard !board.marks.isEmpty else { return source }
    guard
      let context = CGContext(
        data: nil, width: source.width, height: source.height,
        bitsPerComponent: 8, bytesPerRow: 0,
        space: source.colorSpace?.model == .rgb
          ? source.colorSpace! : CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
    context.scaleBy(x: scale, y: scale)
    context.translateBy(x: -bounds.minX, y: -bounds.minY)
    draw()
    return context.makeImage()
  }

  private func units(_ length: CGFloat) -> String {
    RulerFormat.current.label(CGSize(width: length, height: 0), scale: scale)
  }

  private func label(_ caption: Caption, avoiding occupied: inout [CGRect]) {
    let point = caption.center
    let vertical = caption.vertical
    let size = caption.label.size
    let halfW = size.width / 2
    let halfH = size.height / 2
    guard size.width <= bounds.width, size.height <= bounds.height else { return }
    // A short distance can sit beside an object with its own centered caption.
    // Keep short readings below or to the right before trying the opposite side.
    func placement(_ offset: CGFloat) -> CGRect {
      let x = point.x + (vertical ? offset : 0)
      let y = point.y + (vertical ? 0 : offset)
      return CGRect(
        x: max(bounds.minX, min(x - halfW, bounds.maxX - 2 * halfW)),
        y: max(bounds.minY, min(y - halfH, bounds.maxY - 2 * halfH)),
        width: 2 * halfW, height: 2 * halfH)
    }
    let offsets: [CGFloat] =
      vertical
      ? [0, halfW + 6, -size.width - 20, size.width + 10]
      : [0, -size.height - 4, size.height + 20, -2 * size.height - 8]
    let frame =
      offsets.lazy.map(placement).first { candidate in
        !occupied.contains(where: { $0.intersects(candidate) })
      } ?? placement(0)
    occupied.append(frame)
    caption.label.draw(in: frame)
  }

  private struct Caption {
    let label: RulerLabel
    let center: CGPoint
    let vertical: Bool
  }

  @discardableResult
  func draw() -> [CGRect] {
    var captions = [Caption]()
    for horizontal in [true, false] {
      let guides = board.guides(
        horizontal: horizontal,
        in: horizontal ? bounds.minY...bounds.maxY : bounds.minX...bounds.maxX)
      let lines = NSBezierPath()
      blue.setStroke()
      lines.lineWidth = 1
      for g in guides {
        lines.move(to: horizontal ? CGPoint(x: bounds.minX, y: g) : CGPoint(x: g, y: bounds.minY))
        lines.line(to: horizontal ? CGPoint(x: bounds.maxX, y: g) : CGPoint(x: g, y: bounds.maxY))
      }
      lines.stroke()
      for (lo, hi) in zip(guides, guides.dropFirst()) {
        let mid = (hi + lo) / 2
        let label = RulerLabel(units(hi - lo), compact: true)
        let center =
          horizontal
          ? CGPoint(x: bounds.minX + label.size.width / 2 + 12, y: mid)
          : CGPoint(x: mid, y: bounds.maxY - 20)
        captions.append(Caption(label: label, center: center, vertical: horizontal))
      }
    }
    for case .object(let rect) in board.marks {
      if let caption = objectOutline(rect) { captions.append(caption) }
    }
    for case .distance(let rect) in board.marks {
      if let caption = distanceLine(rect) { captions.append(caption) }
    }
    var occupied = [CGRect]()
    for caption in captions { label(caption, avoiding: &occupied) }
    return occupied
  }

  func drawObject(_ rect: CGRect) {
    var occupied = [CGRect]()
    if let caption = objectOutline(rect) { label(caption, avoiding: &occupied) }
  }

  private func objectOutline(_ rect: CGRect) -> Caption? {
    guard rect.intersects(bounds) else { return nil }
    let color = ink(CGPoint(x: rect.midX, y: rect.midY))
    color.withAlphaComponent(0.22).setFill()
    rect.fill()
    if min(rect.width, rect.height) <= 2 {
      color.setFill()
      rect.fill()
    } else {
      color.setStroke()
      let path = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
      path.lineWidth = 1
      path.stroke()
    }
    guard bounds.contains(rect) else { return nil }
    let label = RulerLabel(RulerFormat.current.label(rect.size, scale: scale))
    let small = rect.width < label.size.width + 10 || rect.height < label.size.height + 10
    let y = small ? (rect.minY < bounds.minY + 30 ? rect.maxY + 18 : rect.minY - 18) : rect.midY
    return Caption(label: label, center: CGPoint(x: rect.midX, y: y), vertical: false)
  }

  func drawDistance(_ rect: CGRect) {
    var occupied = [CGRect]()
    if let caption = distanceLine(rect) { label(caption, avoiding: &occupied) }
  }

  /// Keep the entire end cap inside the measured interval, even at 2×.
  static func drawSpan(_ rect: CGRect, color: NSColor) {
    color.setFill()
    if rect.width > 0 {
      rect.insetBy(dx: 0, dy: -0.5).fill()
      let width = min(1, rect.width)
      for x in [rect.minX, rect.maxX - width] {
        CGRect(x: x, y: rect.minY - 3, width: width, height: 6).fill()
      }
    } else if rect.height > 0 {
      rect.insetBy(dx: -0.5, dy: 0).fill()
      let height = min(1, rect.height)
      for y in [rect.minY, rect.maxY - height] {
        CGRect(x: rect.minX - 3, y: y, width: 6, height: height).fill()
      }
    }
  }

  private func distanceLine(_ rect: CGRect) -> Caption? {
    guard rect.minX >= bounds.minX, rect.minY >= bounds.minY, rect.maxX <= bounds.maxX,
      rect.maxY <= bounds.maxY
    else {
      return nil
    }
    let horizontal = rect.width > 0
    let length = horizontal ? rect.width : rect.height
    Self.drawSpan(rect, color: ink(CGPoint(x: rect.midX, y: rect.midY)))
    let label = RulerLabel(units(length), compact: true)
    return Caption(label: label, center: label.distanceCenter(in: rect), vertical: !horizontal)
  }
}
