import CoreGraphics

package enum RulerTolerance: Int, CaseIterable {
  case zero = 0
  case low = 7
  case medium = 13
  case high = 26

  package func stepped(by step: Int, wrapping: Bool = false) -> Self {
    let levels = Self.allCases
    let next = levels.firstIndex(of: self)! + step
    if wrapping && next == levels.count { return .zero }
    return levels[min(levels.count - 1, max(0, next))]
  }
}

/// A read-only copy of a frozen display or image in bottom-left coordinates.
/// All matching uses integer raster edges. Only the public UI boundary uses points.
package final class EdgeMap {
  private let bitmap: CGContext
  private let pixels: UnsafePointer<UInt8>
  package let scale: CGFloat
  let width: Int
  let height: Int

  package let rulerTolerance: Int?
  package let useLetterBounds: Bool

  package init?(
    _ image: CGImage, width: CGFloat, rulerTolerance: RulerTolerance? = nil,
    useLetterBounds: Bool = true, threshold: Int? = nil
  ) {
    self.useLetterBounds = useLetterBounds
    self.rulerTolerance = rulerTolerance.map { threshold ?? $0.rawValue }
    let density = CGFloat(image.width) / width
    guard density.isFinite, density > 0, density <= 128,
      let context = CGContext(
        data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = context.data
    else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    bitmap = context
    pixels = UnsafePointer(data.assumingMemoryBound(to: UInt8.self))
    self.width = image.width
    self.height = image.height
    scale = density
  }

  package func sample(at point: CGPoint) -> (CGFloat, CGFloat, CGFloat) {
    let x = min(width - 1, pixel(point.x, horizontal: true))
    let y = min(height - 1, pixel(point.y, horizontal: false))
    let i = ((height - 1 - y) * width + x) * 4
    return (CGFloat(pixels[i]) / 255, CGFloat(pixels[i + 1]) / 255, CGFloat(pixels[i + 2]) / 255)
  }

  func pixel(_ value: CGFloat, horizontal: Bool) -> Int {
    let extent = horizontal ? width : height
    return Int(min(CGFloat(extent), max(0, value * scale)).rounded())
  }

  package func points(_ pixels: Int) -> CGFloat { CGFloat(pixels) / scale }

  // A drag revisits almost the same scanlines on every pointer event. Cache one
  // proven blank interval and one foreground pixel per line on this frozen frame.
  private struct LineProbe {
    var color = -1
    var clear = 0..<0
    var hit = -1
  }
  private lazy var probes = Array(repeating: LineProbe(), count: width + height)

  func isBackdrop(
    _ line: Int, horizontal: Bool, across: Range<Int>, reference: (Int, Int), tolerance: Int = 36,
    perChannel: Bool = false
  ) -> Bool {
    let ref = ((height - 1 - reference.1) * width + reference.0) * 4
    let r = Int(pixels[ref])
    let g = Int(pixels[ref + 1])
    let b = Int(pixels[ref + 2])
    let color = (perChannel ? 1 << 40 : 0) | (tolerance << 24) | (r << 16) | (g << 8) | b
    let key = horizontal ? line : width + line
    var probe = probes[key]
    if probe.color != color { probe = LineProbe(color: color) }
    if across.contains(probe.hit) { return false }
    let checked = probe.clear.clamped(to: across)
    if checked == across { return true }

    func firstHit(in range: Range<Int>) -> Int? {
      let step = horizontal ? -width * 4 : 4
      var i =
        horizontal
        ? ((height - 1 - range.lowerBound) * width + line) * 4
        : ((height - 1 - line) * width + range.lowerBound) * 4
      for position in range {
        let hit =
          perChannel
          ? exceedsTolerance(i, ref, tolerance: tolerance)
          : abs(r - Int(pixels[i])) + abs(g - Int(pixels[i + 1])) + abs(b - Int(pixels[i + 2]))
            > tolerance
        if hit {
          return position
        }
        i += step
      }
      return nil
    }
    if let hit = firstHit(in: across.lowerBound..<checked.lowerBound)
      ?? firstHit(in: checked.upperBound..<across.upperBound)
    {
      probe.hit = hit
      probes[key] = probe
      return false
    }
    probe.clear =
      checked.isEmpty
      ? across
      : min(
        probe.clear.lowerBound, across.lowerBound)..<max(probe.clear.upperBound, across.upperBound)
    probes[key] = probe
    return true
  }

  @inline(__always)
  func differsFromBackdrop(_ i: Int, _ j: Int, reference: Int, cross: Int, horizontal: Bool) -> Bool {
    let a =
      4
      * (horizontal
        ? (height - 1 - cross) * width + reference : (height - 1 - reference) * width + cross)
    let b = 4 * (horizontal ? (height - 1 - j) * width + i : (height - 1 - i) * width + j)
    return exceedsTolerance(a, b, tolerance: rulerTolerance ?? 0)
  }

  @inline(__always)
  private func exceedsTolerance(_ a: Int, _ b: Int, tolerance: Int) -> Bool {
    for channel in 0..<3 {
      if abs(Int(pixels[a + channel]) - Int(pixels[b + channel])) > tolerance { return true }
    }
    return false
  }

  /// Sample the difference across a boundary at i, on an orthogonal scanline j.
  @inline(__always)
  func isEdge(_ i: Int, at j: Int, horizontal: Bool, minimum: Int = 54) -> Bool {
    if let rulerTolerance {
      let b = 4 * (horizontal ? (height - 1 - j) * width + i : (height - 1 - i) * width + j)
      let a = b - (horizontal ? 4 : -4 * width)
      return exceedsTolerance(a, b, tolerance: rulerTolerance)
    }
    return difference(i - 1, i, at: j, horizontal: horizontal) >= minimum
  }

  @inline(__always)
  func difference(_ from: Int, _ to: Int, at j: Int, horizontal: Bool) -> Int {
    let w = width
    let a = 4 * (horizontal ? (height - 1 - j) * w + from : (height - 1 - from) * w + j)
    let b = a + (to - from) * (horizontal ? 4 : -4 * w)
    return abs(Int(pixels[a]) - Int(pixels[b]))
      + abs(Int(pixels[a + 1]) - Int(pixels[b + 1]))
      + abs(Int(pixels[a + 2]) - Int(pixels[b + 2]))
  }

  private func edge(_ point: CGPoint, horizontal: Bool, direction: Int, limit: CGFloat?) -> Int? {
    let axis = horizontal ? width : height
    let cross = horizontal ? height : width
    let origin = pixel(horizontal ? point.x : point.y, horizontal: horizontal)
    let center = pixel(horizontal ? point.y : point.x, horizontal: !horizontal)
    let radius = limit.map { Int($0 * scale) } ?? axis
    for distance in 0...radius {
      let i = origin + distance * direction
      if i <= 0 || i >= axis { return max(0, min(i, axis)) }
      // Start on the exact cursor row or column. Crop snapping instead
      // requires neighboring evidence to avoid jumping to isolated noise.
      if rulerTolerance != nil {
        if isEdge(i, at: min(center, cross - 1), horizontal: horizontal) { return i }
        continue
      }
      var votes = 0
      for j in (center - 2)...(center + 2) where j >= 0 && j < cross {
        if isEdge(i, at: j, horizontal: horizontal) { votes += 1 }
        if votes >= 2 { return i }
      }
    }
    return nil
  }

  package func snap(_ p: CGPoint) -> CGPoint {
    let reading = rulerTolerance == nil ? nil : intervals(at: p).gaps
    func nearest(_ horizontal: Bool, _ value: CGFloat) -> CGFloat {
      let gap = horizontal ? reading?.horizontal : reading?.vertical
      let candidates: [CGFloat]
      if let gap {
        let bounds = [points(gap.lower), points(gap.upper)]
        candidates = bounds.filter { abs($0 - value) <= 7 }
      } else {
        let edges: [Int] = [-1, 1].compactMap { direction in
          edge(p, horizontal: horizontal, direction: direction, limit: 7)
        }
        candidates = edges.map(points)
      }
      return candidates.min { abs($0 - value) < abs($1 - value) } ?? value
    }
    return CGPoint(x: nearest(true, p.x), y: nearest(false, p.y))
  }

  private func intervals(at point: CGPoint, includeScreenEdges: Bool = true)
    -> (gaps: GapMeasurement, touchesGlyph: Bool)
  {
    var touchesGlyph = false
    func boundary(_ p: CGPoint, horizontal: Bool, direction: Int, glyphOnly: Bool = false) -> Int? {
      guard let hit = edge(p, horizontal: horizontal, direction: direction, limit: nil) else {
        return nil
      }
      if rulerTolerance != nil,
        let projected = glyphBoundary(
          hit: hit,
          origin: pixel(horizontal ? p.x : p.y, horizontal: horizontal),
          cross: pixel(horizontal ? p.y : p.x, horizontal: !horizontal),
          horizontal: horizontal, direction: direction)
      {
        touchesGlyph = true
        // In contour mode the click still needs to recognize text so the
        // card detector cannot replace the live reading with a wider box.
        return useLetterBounds ? projected : hit
      }
      return glyphOnly ? nil : hit
    }
    func scan(_ horizontal: Bool) -> PixelGap? {
      guard let lo = boundary(point, horizontal: horizontal, direction: -1),
        let hi = boundary(point, horizontal: horizontal, direction: 1)
      else { return nil }
      return PixelGap(lo, hi)
    }
    var y = scan(false)
    var x = scan(true)
    // In a bounded list row the pointer can be level with an ascender or
    // padding, missing the final lowercase letter entirely. A second ray along
    // the middle of that same row may shorten the gap, never cross a raw hit.
    if useLetterBounds, rulerTolerance != nil, let row = y, row.lower > 0, row.upper < height,
      (8...32).contains(points(row.length)), row.middle != pixel(point.y, horizontal: false),
      let gap = x
    {
      let middle = CGPoint(x: point.x, y: points(row.middle))
      let low = boundary(middle, horizontal: true, direction: -1, glyphOnly: true) ?? gap.lower
      let high = boundary(middle, horizontal: true, direction: 1, glyphOnly: true) ?? gap.upper
      x = PixelGap(max(low, gap.lower), min(high, gap.upper))
    }
    if !includeScreenEdges {
      if x?.lower == 0 || x?.upper == width { x = nil }
      if y?.lower == 0 || y?.upper == height { y = nil }
    }
    return (GapMeasurement(horizontal: x, vertical: y), touchesGlyph)
  }

  package func measurement(at point: CGPoint) -> GapMeasurement? {
    let reading = intervals(at: point, includeScreenEdges: false).gaps
    return reading.horizontal == nil && reading.vertical == nil ? nil : reading
  }

  /// An object probe can mistake two text columns and the row shading for
  /// a card. Preserve the same glyph boundaries that were shown on hover.
  package func rulerMark(at point: CGPoint) -> RulerMark? {
    let (gaps, touchesGlyph) = intervals(at: point, includeScreenEdges: false)
    guard let x = gaps.horizontal, let y = gaps.vertical else {
      return RulerMark.held(gaps, horizontal: gaps.horizontal != nil, at: point, scale: scale)
    }
    if !touchesGlyph, let box = object(at: point) { return .object(box) }
    return .object(
      CGRect(
        x: points(x.lower), y: points(y.lower), width: points(x.length), height: points(y.length)))
  }

  /// Only the live ruler can measure up to a screen edge or a mark. Keep these
  /// virtual boundaries out of object detection and mirrored crop margins.
  package func rulerReading(
    at point: CGPoint, board: RulerBoard, snapToGuides: Bool = true, snapToAreas: Bool = true
  ) -> GapMeasurement? {
    let reading = intervals(at: point).gaps
    func interval(horizontal: Bool) -> PixelGap? {
      guard let range = horizontal ? reading.horizontal : reading.vertical else {
        return nil
      }
      let origin = pixel(horizontal ? point.x : point.y, horizontal: horizontal)
      var low = range.lower
      var high = range.upper
      func stop(_ coordinate: CGFloat) {
        let edge = pixel(coordinate, horizontal: horizontal)
        if edge < origin { low = max(low, edge) }
        if edge > origin { high = min(high, edge) }
      }
      for mark in board.marks {
        switch mark {
        case .guide(let runsHorizontally, let position)
        where snapToGuides && runsHorizontally != horizontal:
          stop(position)
        case .object(let rect) where snapToAreas:
          if horizontal, point.y >= rect.minY, point.y < rect.maxY {
            stop(rect.minX)
            stop(rect.maxX)
          } else if !horizontal, point.x >= rect.minX, point.x < rect.maxX {
            stop(rect.minY)
            stop(rect.maxY)
          }
        default: break
        }
      }
      return PixelGap(low, high)
    }
    let x = interval(horizontal: true)
    let y = interval(horizontal: false)
    guard x != nil || y != nil else { return nil }
    return GapMeasurement(horizontal: x, vertical: y)
  }

  package func span(_ p: CGPoint) -> CGRect {
    let reading = intervals(at: p).gaps
    let x = reading.horizontal
    let y = reading.vertical
    return CGRect(
      x: x.map { points($0.lower) } ?? p.x, y: y.map { points($0.lower) } ?? p.y,
      width: points(x?.length ?? 0), height: points(y?.length ?? 0))
  }
}
