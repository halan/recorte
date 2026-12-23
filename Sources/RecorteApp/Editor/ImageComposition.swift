import AppKit

extension ScreenshotPlacement {
  static func nearest(_ point: CGPoint, size: CGSize, zoom: CGFloat) -> Self {
    let distances: [(Self, CGFloat)] = [
      (.left, point.x), (.right, size.width - point.x),
      (.below, point.y), (.above, size.height - point.y),
    ]
    let threshold = min(22 / zoom, min(size.width, size.height) / 5)
    guard let first = distances.min(by: { $0.1 < $1.1 }), first.1 <= threshold else { return .overlay }
    return first.0
  }
}

enum ImageCorner: CaseIterable {
  case bottomLeft, bottomRight, topLeft, topRight

  var right: Bool { self == .bottomRight || self == .topRight }
  var top: Bool { self == .topLeft || self == .topRight }

  func point(in box: CGRect) -> CGPoint {
    CGPoint(x: right ? box.maxX : box.minX, y: top ? box.maxY : box.minY)
  }

  /// Project the pointer onto the original diagonal, holding the opposite corner still.
  func resize(_ box: CGRect, by delta: CGPoint, scale: CGFloat, limit: CGSize?) -> CGRect {
    let dx = right ? delta.x : -delta.x, dy = top ? delta.y : -delta.y
    let w = box.width, h = box.height
    guard w > 0, h > 0 else { return box }
    var factor = 1 + (dx * w + dy * h) / (w * w + h * h)
    factor = max(factor, min(1, 8 / min(w, h)))
    if let limit {
      factor = min(
        factor, (right ? limit.width - box.minX : box.maxX) / w,
        (top ? limit.height - box.minY : box.maxY) / h)
    }
    let width = max(1, (w * factor * scale).rounded()) / scale
    let height = max(1, (h * factor * scale).rounded()) / scale
    return CGRect(
      x: right ? box.minX : box.maxX - width, y: top ? box.minY : box.maxY - height,
      width: width, height: height)
  }
}

extension Canvas {
  var selectedImage: CGRect? {
    guard let selected, marks.indices.contains(selected), marks[selected].tool == .image else { return nil }
    return marks[selected].extent
  }

  func imageCorner(at point: CGPoint) -> ImageCorner? {
    guard let box = selectedImage else { return nil }
    return ImageCorner.allCases.first { corner in
      let p = corner.point(in: box)
      return hypot(p.x - point.x, p.y - point.y) <= 8 / zoom
    }
  }

  func canRender(_ rect: CGRect) -> Bool {
    let scale = imageScale
    let width: CGFloat = (rect.width * scale).rounded()
    let height: CGFloat = (rect.height * scale).rounded()
    let ratio = CGFloat(backdrop.padding) / 100
    let extra: CGFloat = 2 * (min(width, height) * ratio).rounded()
    let pixels: CGFloat = (width + extra) * (height + extra)
    return pixels > 0 && pixels <= 65_000_000
  }

  func contentBounds(ignoring index: Int? = nil) -> CGRect {
    let current = CGRect(origin: .zero, size: source.size)
    var frame = originalFrame ?? current
    for (i, mark) in marks.enumerated() where i != index {
      if mark.tool == .image {
        frame = frame.union(mark.extent)
      } else {
        // Preserve existing ink, including marks added in a previously empty margin.
        frame = frame.union(
          objectBounds(mark).insetBy(
            dx: -baseStroke * mark.weight,
            dy: -baseStroke * mark.weight
          ).intersection(current))
      }
    }
    let scale = imageScale
    return frame.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
      .applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
  }

  /// Reframe only when the gesture ends. Reflowing while dragging would move
  /// the document origin and change the zoom underneath the pointer.
  @discardableResult
  func fitImages() -> Bool {
    guard expandsImages else { return true }
    let frame = contentBounds()
    let current = CGRect(origin: .zero, size: source.size)
    guard frame != current else { return true }
    guard canRender(frame), let editor = window as? Editor else { return false }
    let scale = imageScale
    let dx = -frame.minX, dy = -frame.minY
    guard
      let context = CGContext(
        data: nil, width: Int((frame.width * scale).rounded()),
        height: Int((frame.height * scale).rounded()), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
      let base = source.cgImage(forProposedRect: nil, context: nil, hints: nil)
    else { return false }
    context.scaleBy(x: scale, y: scale)
    context.draw(base, in: current.offsetBy(dx: dx, dy: dy))
    guard let pixels = context.makeImage() else { return false }
    var result = marks
    for i in result.indices {
      result[i].translate(dx, dy)
      result[i].relatedText = result[i].relatedText.map { $0.offsetBy(dx: dx, dy: dy) }
      result[i].weight *= baseStroke / max(3, frame.width / 320)
      if result[i].tool.isMask {
        result[i].sampleOrigin.x += dx
        result[i].sampleOrigin.y += dy
      }
    }
    let original = (originalFrame ?? current).offsetBy(dx: dx, dy: dy)
    let index = selected
    var movedCoverage = coverage
    movedCoverage.translateDocument(x: dx, y: dy)
    editor.replaceScroll(nil, image: NSImage(cgImage: pixels, size: frame.size))
    originalFrame = original
    coverage = movedCoverage
    marks = result
    selected = index
    return true
  }

  func positionImage(_ side: ScreenshotPlacement, originalSize: Bool = false) {
    guard let i = selected, let box = selectedImage, let image = marks[i].effect else { return }
    let frame = expandsImages ? contentBounds(ignoring: i) : CGRect(origin: .zero, size: source.size)
    let layout = side.layout(
      base: frame.size, addition: originalSize ? image.size : box.size,
      scale: imageScale, center: CGPoint(x: frame.width / 2, y: frame.height / 2))
    var next = layout.extra.offsetBy(
      dx: frame.minX - layout.original.minX,
      dy: frame.minY - layout.original.minY)
    if originalSize && expandsImages {
      next = CGRect(
        x: box.minX, y: box.maxY - image.size.height,
        width: image.size.width, height: image.size.height)
    }
    guard next != box, canRender(frame.union(next)) else { return }
    checkpoint()
    marks[i].a = next.origin
    marks[i].b = CGPoint(x: next.maxX, y: next.maxY)
    fitImages()
    needsDisplay = true
  }
}

extension Canvas {
  func moveImage(_ i: Int, to rect: CGRect) {
    let scale = imageScale
    var x = (rect.minX * scale).rounded() / scale
    var y = (rect.minY * scale).rounded() / scale
    if !expandsImages {
      x = min(source.size.width - rect.width, max(0, x))
      y = min(source.size.height - rect.height, max(0, y))
    }
    let box = CGRect(x: x, y: y, width: rect.width, height: rect.height)
    guard canRender(contentBounds(ignoring: i).union(box)) else { return }
    marks[i].a = box.origin
    marks[i].b = CGPoint(x: box.maxX, y: box.maxY)
    needsDisplay = true
  }

  func drawImageControls(_ context: CGContext) {
    context.saveGState()
    defer { context.restoreGState() }
    context.setStrokeColor(NSColor.controlAccentColor.cgColor)
    if let hint = dropHint {
      var zone = area
      switch hint {
      case .left: zone.size.width *= 0.15
      case .right: zone.size.width *= 0.15; zone.origin.x = area.maxX - zone.width
      case .above: zone.size.height *= 0.15; zone.origin.y = area.maxY - zone.height
      case .below: zone.size.height *= 0.15
      case .overlay: break
      }
      context.setFillColor(NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor)
      context.fill(zone)
      context.stroke(zone.insetBy(dx: 1, dy: 1), width: 2)
      return
    }
    guard let image = selectedImage, let selected else { return }
    let box = CGRect(
      x: area.minX + image.minX * zoom, y: area.minY + image.minY * zoom,
      width: image.width * zoom, height: image.height * zoom)
    if dragging && expandsImages && !area.contains(box) {
      // Show overflow without painting over masks that cover the existing document.
      let frame = area.union(box)
      context.saveGState()
      context.addRects([frame, area])
      context.clip(using: .evenOdd)
      backdrop.drawBackground(context, frame: frame)
      marks[selected].effect?.draw(in: box)
      context.restoreGState()
      context.saveGState()
      context.setLineDash(phase: 0, lengths: [4, 3])
      context.stroke(frame, width: 1)
      context.restoreGState()
    }
    context.stroke(box, width: 1.5)
    context.setFillColor(NSColor.white.cgColor)
    context.setLineWidth(1.5)
    for corner in ImageCorner.allCases {
      let p = corner.point(in: box)
      context.addEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
      context.drawPath(using: .fillStroke)
    }
  }
}
