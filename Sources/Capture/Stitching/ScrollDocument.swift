import CoreGraphics

/// A strip retains a small overlap for local seam repair. No previous full
/// viewport has to stay resident after the next frame has been accepted.
private struct ScrollStrip {
  let pixels: CGImage
  let emptyRows: [Bool]
  let overlap: Int
  var adjustment = 0
  var start: Int { overlap + adjustment }
  var height: Int { pixels.height - start }

  init?(_ image: CGImage, rows: Range<Int>, spare: Int) {
    let range = (rows.lowerBound - spare)..<rows.upperBound
    guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= image.height,
      let crop = image.cropping(
        to: CGRect(x: 0, y: range.lowerBound, width: image.width, height: range.count)),
      let context = CGContext(
        data: nil, width: image.width, height: range.count, bitsPerComponent: 8,
        bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
      let data = context.data
    else { return nil }
    context.interpolationQuality = .none
    context.draw(crop, in: CGRect(x: 0, y: 0, width: image.width, height: range.count))
    guard let copy = context.makeImage() else { return nil }
    pixels = copy
    overlap = spare
    let rgb = data.assumingMemoryBound(to: UInt8.self)
    emptyRows = (0..<range.count).map { y in
      let left = y * image.width * 4
      for index in stride(from: left + 4, to: left + image.width * 4, by: 4) {
        for channel in 0..<3 where abs(Int(rgb[left + channel]) - Int(rgb[index + channel])) > 12 {
          return false
        }
      }
      return true
    }
  }

  func slice(_ rows: Range<Int>) -> CGImage? {
    pixels.cropping(
      to: CGRect(x: 0, y: start + rows.lowerBound, width: pixels.width, height: rows.count))
  }
}

package struct ScrollDocument {
  package enum AppendResult: Equatable { case added, noMovement, uncertain, limit, failed }
  package struct Join: Equatable {
    package let row: Int
    package let adjustment: Int
    package let limits: ClosedRange<Int>
  }

  private var strips: [ScrollStrip] = []
  private var viewportHeight = 0
  private var header = 0
  private var footer = 0
  private var shadow = 0
  package private(set) var revision = 0
  private var retainedRows = 0
  package private(set) var height = 0
  package var width: Int { strips.first?.pixels.width ?? 0 }
  package var count: Int { strips.count }
  package var joins: [Join] {
    var y = strips.first?.height ?? 0
    return strips.dropFirst().map { strip in
      defer { y += strip.height }
      return Join(
        row: y, adjustment: strip.adjustment,
        limits: -strip.overlap...min(96, strip.pixels.height - strip.overlap - 1))
    }
  }

  package init() {}

  package mutating func append(_ image: CGImage, alignment: FrameAlignment?) -> AppendResult {
    let h = image.height
    let w = image.width
    guard w > 0, h > 0, count < 500 else { return .limit }
    if strips.isEmpty {
      guard h <= 60_000_000 / w else { return .limit }
      guard let strip = ScrollStrip(image, rows: 0..<h, spare: 0) else { return .failed }
      strips.append(strip)
      height = h
      viewportHeight = h
      retainedRows = h
      return .added
    }
    guard w == width, h == viewportHeight, let match = alignment,
      (1...h).contains(match.overlap), match.fixedTop >= 0, match.fixedBottom >= 0,
      (0...24).contains(match.shadow), match.shadow == 0 || match.fixedBottom > 0,
      match.fixedTop < match.overlap, match.fixedBottom < match.overlap - match.fixedTop
    else { return .uncertain }
    if match.overlap == h { return .noMovement }
    let step = h - match.overlap
    let firstJoin = strips.count == 1
    let bottom = max(footer, match.fixedBottom)
    // Keep the final visible rows, including those under a translucent shadow.
    // On the next join take these same rows from the clear overlap instead.
    let depth = max(shadow, match.shadow)
    let replace = firstJoin ? depth : min(depth, strips[strips.count - 1].height - 1)
    guard bottom + replace + match.fixedTop < match.overlap else { return .uncertain }
    // White padding on a toolbar can coincide with a paragraph gap on the
    // first join. Only refine a known footer into an untouched, blank tail.
    let padding = firstJoin ? 0 : bottom - footer
    let trim = firstJoin ? 0 : padding + replace
    if trim > 0 {
      guard footer > 0, let last = strips.last, last.adjustment == 0, trim < last.height,
        last.emptyRows.dropLast(replace).suffix(padding).allSatisfy({ $0 })
      else { return .uncertain }
    }
    let spare = min(96, max(0, match.overlap - bottom - replace - match.fixedTop))
    guard retainedRows + step + spare + replace <= 85_000_000 / w,
      height + step <= 60_000_000 / w
    else { return .limit }
    let rows = (match.overlap - bottom - replace)..<(h - bottom)
    guard let strip = ScrollStrip(image, rows: rows, spare: spare) else { return .failed }
    if firstJoin {
      if match.fixedTop > 0 || bottom > 0 {
        guard
          let first = ScrollStrip(strips[0].pixels, rows: match.fixedTop..<(h - bottom - replace), spare: 0)
        else { return .failed }
        strips[0] = first
        height = first.height
        retainedRows = first.height
      }
      header = match.fixedTop
    } else if trim > 0, let last = strips.last {
      guard
        let shorter = ScrollStrip(
          last.pixels, rows: last.overlap..<(last.pixels.height - trim), spare: last.overlap)
      else { return .failed }
      strips[strips.count - 1] = shorter
      height -= trim
      retainedRows -= trim
    }
    footer = bottom
    shadow = depth
    strips.append(strip)
    retainedRows += step + replace + spare
    height += step + replace
    return .added
  }

  /// Negative values restore rows from the overlap. Positive values skip repeated rows.
  @discardableResult
  package mutating func adjust(join index: Int, by offset: Int) -> Bool {
    let seams = joins
    guard seams.indices.contains(index), seams[index].limits.contains(offset) else { return false }
    let nextHeight = height - offset + seams[index].adjustment
    guard nextHeight <= 60_000_000 / width else { return false }
    strips[index + 1].adjustment = offset
    height = nextHeight
    revision += 1
    return true
  }

  package var emptyRows: [Bool] {
    var result = [Bool]()
    result.reserveCapacity(height)
    for strip in strips { result.append(contentsOf: strip.emptyRows[strip.start...]) }
    return result
  }

  /// Return only the requested rows. The preview can draw a visible region without
  /// making a second full-sized bitmap every time a join or a cut changes.
  package func render(rows: Range<Int>) -> CGImage? {
    guard !rows.isEmpty, rows.lowerBound >= 0, rows.upperBound <= height else { return nil }
    var offset = 0
    var images: [CGImage] = []
    for strip in strips {
      let limit = offset + strip.height
      if rows.lowerBound < limit {
        let start = max(0, rows.lowerBound - offset)
        let end = min(strip.height, rows.upperBound - offset)
        guard let image = strip.slice(start..<end) else { return nil }
        images.append(image)
      }
      if limit >= rows.upperBound { break }
      offset = limit
    }
    if images.count == 1 { return images[0] }
    return compositePixels(images, vertical: true)
  }
}

extension ScrollDocument {
  /// Replace a narrow band around one seam, only after locating unique content
  /// on both sides. Preserve every other strip and its manual registration.
  package mutating func retake(join index: Int, using image: CGImage) -> Bool {
    let seams = joins
    guard seams.indices.contains(index), image.width == width, image.height == viewportHeight
    else { return false }
    let upper = strips[index]
    let lower = strips[index + 1]
    let cut = seams[index].row
    let inset = min(40, viewportHeight / 10, upper.height - 1, lower.height - 1)
    let span = min(96, viewportHeight / 4, cut - inset, height - cut - inset)
    guard inset >= 4, span >= 32 else { return false }
    let visible = header..<(viewportHeight - footer)
    guard let before = render(rows: (cut - inset - span)..<(cut - inset)),
      let after = render(rows: (cut + inset)..<(cut + inset + span)),
      let a = uniqueAnchor(before, in: image, visible: visible),
      let b = uniqueAnchor(after, in: image, visible: visible),
      b.lowerBound > a.upperBound + inset
    else { return false }
    let split = a.upperBound + inset
    let difference = b.lowerBound - split - inset
    let spare = min(96, split - header)
    let newSize = height + difference
    let storage = retainedRows + difference + spare - lower.start
    guard newSize > 0, newSize <= 60_000_000 / width, storage <= 85_000_000 / width else {
      return false
    }
    func crop(_ image: CGImage, _ range: Range<Int>) -> CGImage? {
      image.cropping(to: CGRect(x: 0, y: range.lowerBound, width: width, height: range.count))
    }
    guard let left = crop(upper.pixels, 0..<(upper.pixels.height - inset)),
      let freshTop = crop(image, a.upperBound..<split),
      let freshBottom = crop(image, (split - spare)..<b.lowerBound),
      let right = lower.slice(inset..<lower.height),
      let first = compositePixels([left, freshTop], vertical: true),
      let second = compositePixels([freshBottom, right], vertical: true),
      var partA = ScrollStrip(first, rows: upper.overlap..<first.height, spare: upper.overlap),
      let partB = ScrollStrip(second, rows: spare..<second.height, spare: spare)
    else { return false }
    partA.adjustment = upper.adjustment
    strips[index] = partA
    strips[index + 1] = partB
    height = newSize
    retainedRows = storage
    revision += 1
    return true
  }
}
