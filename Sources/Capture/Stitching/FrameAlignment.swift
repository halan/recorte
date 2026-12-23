import CoreGraphics

/// Rows use the raster's top-left origin, including after rotating a horizontal capture.
package struct FrameAlignment: Equatable, Sendable {
  package let overlap: Int
  package let fixedTop: Int
  package let fixedBottom: Int

  package let shadow: Int
  fileprivate var topColumns: Range<Int>?
  fileprivate var bottomColumns: Range<Int>?
  fileprivate var toolbarHeight = 0

  package init(overlap: Int, fixedTop: Int = 0, fixedBottom: Int = 0, shadow: Int = 0) {
    self.shadow = shadow
    self.overlap = overlap
    self.fixedTop = fixedTop
    self.fixedBottom = fixedBottom
  }
}

private struct RowProfile {
  static let width = 64
  let height: Int
  let values: [UInt8]
  let detail: [Int]

  init?(_ frame: CGImage) {
    let w = Self.width
    let h = frame.height
    var bytes = [UInt8](repeating: 0, count: h * w)
    let rendered = bytes.withUnsafeMutableBytes { buffer -> Bool in
      guard
        let context = CGContext(
          data: buffer.baseAddress, width: w, height: h,
          bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)
      else { return false }
      context.interpolationQuality = .medium
      context.draw(frame, in: CGRect(x: 0, y: 0, width: w, height: h))
      return true
    }
    guard rendered else { return nil }
    height = h
    values = bytes
    detail = (0..<h).map { row in
      var variation = 0
      let start = row * w
      for x in (start + 1)..<(start + w) {
        variation += abs(Int(bytes[x]) - Int(bytes[x - 1]))
      }
      return variation
    }
  }

  func distance(_ row: Int, to other: RowProfile, _ otherRow: Int) -> Int {
    let a = row * Self.width
    let b = otherRow * Self.width
    var error = 0
    for x in 0..<Self.width {
      error += abs(Int(values[a + x]) - Int(other.values[b + x]))
    }
    return error
  }

  /// A sticky toolbar may update a button while its other controls stay put.
  /// Require a shared edge outside the changing columns, and bound their union
  /// across the entire band so scrolling lines cannot each hide a different area.
  func stationaryFooter(against next: RowProfile) -> Int {
    var changed: UInt64 = 0
    var rows = 0
    for row in (height - height / 2..<height).reversed() {
      if distance(row, to: next, row) > 2 {
        let start = row * Self.width
        var anchored = false
        var previousStable = false
        for x in 0..<Self.width {
          let i = start + x
          let stable = abs(Int(values[i]) - Int(next.values[i])) <= 2
          if !stable { changed |= UInt64(1) << x }
          if stable && previousStable && abs(Int(values[i]) - Int(values[i - 1])) >= 18 {
            anchored = true
          }
          previousStable = stable
        }
        guard anchored, changed.nonzeroBitCount <= Self.width / 5 else { break }
      }
      rows += 1
    }
    return rows
  }

  /// At the same document row, the old frame is darker under a translucent
  /// toolbar shadow. Look for a short ramp across the exposed page background, bounded
  /// by unchanged content above and the opaque separator below.
  func footerShadow(against next: RowProfile, shift: Int, boundary: Int) -> Range<Int>? {
    let limit = min(24, height / 12)
    guard boundary < height - 2, boundary > shift + limit else { return nil }
    var start = boundary
    var previous = 0
    var rises = 0
    for y in (boundary - limit)...min(height - 1, boundary + limit) {
      // Dark glyphs attenuate the shadow. Compare the light background
      // visible on either side of them instead of requiring uniform ink.
      let differences = (0..<Self.width).compactMap { x -> Int? in
        let clear = Int(next.values[(y - shift) * Self.width + x])
        return clear >= 230 ? clear - Int(values[y * Self.width + x]) : nil
      }.sorted()
      let count = differences.count
      let delta = count >= Self.width / 5 ? differences[count / 2] : 0
      if delta > 16 && rises >= 3 && previous >= 7 && start <= boundary && y >= boundary && y - start <= limit
      {
        return start..<y
      }
      guard (1...16).contains(delta), delta >= previous,
        differences[count * 3 / 4] - differences[count / 4] <= 2
      else {
        previous = 0
        rises = 0
        continue
      }
      if previous == 0 { start = y }
      if delta > previous { rises += 1 }
      previous = delta
    }
    return nil
  }

  /// A floating menu has stationary edges on rows where the page beside it moves.
  /// Require a recurring edge at the same horizontal location across several rows.
  func partialColumns(against next: RowProfile, rows: Range<Int>, shift: Int) -> Range<Int>? {
    var hits = [Int](repeating: 0, count: Self.width)
    for row in rows where distance(row, to: next, row) > 48 {
      let start = row * Self.width
      let moved = (row + shift) * Self.width
      for x in 2..<(Self.width - 2) {
        let i = start + x
        guard abs(Int(values[i]) - Int(values[i - 1])) >= 18,
          abs(Int(values[i]) - Int(next.values[i])) <= 2,
          abs(Int(values[i - 1]) - Int(next.values[i - 1])) <= 2
        else { continue }
        // A vertical rule running down the page agrees at the displaced row too.
        if shift != 0, abs(Int(values[i]) - Int(values[moved + x])) < 12,
          abs(Int(values[i - 1]) - Int(values[moved + x - 1])) < 12
        {
          continue
        }
        hits[x] += 1
      }
    }
    guard let left = hits.firstIndex(where: { $0 >= 6 }), let right = hits.lastIndex(where: { $0 >= 6 })
    else { return nil }
    // Allow for the profile filter and a scrollbar cropped on the retry pass.
    return max(0, left - 4)..<min(Self.width, right + 5)
  }

  func stationary(against next: RowProfile, after join: FrameAlignment) -> Bool {
    let end = height - join.fixedBottom - join.shadow
    guard join.fixedTop >= 0, end <= height, end - join.fixedTop >= max(32, height / 6) else { return false }
    let rows = join.fixedTop..<end
    guard rows.allSatisfy({ distance($0, to: next, $0) <= 2 }),
      score(against: next, shift: 0, rows: rows, step: 1) != nil
    else { return false }
    // A partial menu only masks its own columns. Adjacent text still counts.
    for (band, columns) in [
      (0..<join.fixedTop, join.topColumns), (end..<(height - join.toolbarHeight), join.bottomColumns),
    ] {
      guard let columns else { continue }
      for y in band {
        for x in 0..<Self.width where !columns.contains(x) {
          let i = y * Self.width + x
          if abs(Int(values[i]) - Int(next.values[i])) > 2 { return false }
        }
      }
    }
    return true
  }

  /// Normalize by ink, so whitespace cannot overwhelm a small but important mismatch.
  func score(against next: RowProfile, shift: Int, rows: Range<Int>, step: Int) -> Double? {
    var count = 0
    var error = 0.0
    var start = rows.upperBound
    var end = 0
    let total = (rows.count + step - 1) / step
    for y in stride(from: rows.lowerBound, to: rows.upperBound, by: step) {
      let signal = detail[y + shift] + next.detail[y]
      guard signal >= 24 else { continue }
      let difference = distance(y + shift, to: next, y)
      error += min(1, Double(difference) / Double(signal))
      count += 1
      start = min(start, y)
      end = y
      if error > Double(total) * 0.12 { return nil }
    }
    guard count >= 3, end - start >= min(12, rows.count / 4) else { return nil }
    return error / Double(count)
  }
}

/// Compare content at native row resolution. Stationary chrome is excluded from
/// the search and discarded only if it actually conflicts with the moving content.
/// Repeated text with more than one credible displacement requests a smaller step.
package func alignFrames(
  _ first: CGImage, _ second: CGImage, lastJoin: FrameAlignment? = nil
) -> FrameAlignment? {
  guard first.width == second.width, first.height == second.height, first.height >= 80,
    let a = RowProfile(first), let b = RowProfile(second)
  else { return nil }
  let h = first.height
  var prefix = 0
  while prefix < h && a.distance(prefix, to: b, prefix) <= 2 { prefix += 1 }
  if prefix == h {
    return a.detail.contains(where: { $0 >= 24 }) ? FrameAlignment(overlap: h) : nil
  }
  // An animated control can change after the final step. Require a detailed,
  // unchanged body at the last accepted position before ignoring those edges.
  if let lastJoin, a.stationary(against: b, after: lastJoin) {
    return FrameAlignment(overlap: h)
  }
  let suffix = a.stationaryFooter(against: b)
  prefix = min(prefix, h / 3)
  let minimum = max(32, h / 10)
  guard prefix + suffix + minimum <= h else { return nil }

  var matches: [(shift: Int, score: Double)] = []
  func search(from start: Int, excludingLast suffix: Int) {
    guard start + suffix + minimum <= h else { return }
    for shift in 0...(h - minimum - start - suffix) {
      let rows = start..<(h - shift - suffix)
      let step = max(1, rows.count / 72)
      guard let coarse = a.score(against: b, shift: shift, rows: rows, step: step), coarse < 0.12
      else { continue }
      let accurate = step == 1 ? coarse : a.score(against: b, shift: shift, rows: rows, step: 1)
      if let accurate, accurate < 0.09 {
        matches.append((shift, accurate))
      }
    }
  }
  // The same test works at either edge by reversing which frame supplies
  // the displaced row. The bands bound the seam, not the exported image.
  func overlays(shift: Int) -> (top: Range<Int>?, bottom: Range<Int>?) {
    let band = min(h / 3, h - shift)
    let top = a.partialColumns(against: b, rows: 0..<band, shift: shift)
    let bottom = b.partialColumns(against: a, rows: (h - band)..<h, shift: -shift)
    return (top, bottom)
  }
  search(from: prefix, excludingLast: suffix)
  let fallback = matches.isEmpty
  if fallback {
    let mask = overlays(shift: 0)
    let start = max(prefix, mask.top == nil ? 0 : h / 3)
    let end = max(suffix, mask.bottom == nil ? 0 : h / 3)
    guard start > prefix || end > suffix else { return nil }
    search(from: start, excludingLast: end)
    guard let candidate = matches.min(by: { $0.score < $1.score }), candidate.shift > 0,
      h - candidate.shift - start - end >= max(32, h / 6), candidate.score < 0.04
    else { return nil }
  }
  guard let best = matches.min(by: { $0.score < $1.score }) else { return nil }
  let shift = best.shift
  if shift == 0 { return FrameAlignment(overlap: h) }
  guard
    !matches.contains(where: {
      $0.shift != shift && $0.score <= best.score + 0.012
    })
  else { return nil }

  let overlap = h - shift
  func conflict(_ y: Int) -> Bool { a.distance(y + shift, to: b, y) > 24 }
  // Blank rows often coincide at identical screen positions. Keep them unless the
  // overlap proves that a stationary overlay has replaced the underlying pixels.
  let mask = overlays(shift: shift)
  if fallback && mask.top == nil && mask.bottom == nil { return nil }
  let band = min(h / 3, overlap)
  let top = max(mask.top == nil ? 0 : band, (0..<prefix).last(where: conflict).map { $0 + 1 } ?? 0)
  var bottom = ((overlap - suffix)..<overlap).first(where: conflict).map { overlap - $0 } ?? 0
  let toolbarHeight = bottom
  var depth = 0
  if mask.bottom != nil && band > bottom {
    bottom = band
  } else if bottom > 0, let shadow = a.footerShadow(against: b, shift: shift, boundary: h - bottom) {
    depth = shadow.count
    bottom = h - shadow.upperBound
  }
  var match = FrameAlignment(overlap: overlap, fixedTop: top, fixedBottom: bottom, shadow: depth)
  match.topColumns = mask.top
  match.bottomColumns = mask.bottom
  if mask.bottom != nil { match.toolbarHeight = toolbarHeight }
  return match
}

package func overlapRows(_ first: CGImage, _ second: CGImage) -> Int? {
  alignFrames(first, second)?.overlap
}

/// Locate a single anchor at native resolution. A matching paragraph that also
/// occurs elsewhere in the sample cannot safely identify a repair position.
func uniqueAnchor(_ anchor: CGImage, in sample: CGImage, visible: Range<Int>) -> Range<Int>? {
  guard sample.width == anchor.width, anchor.height >= 32, anchor.height <= visible.count,
    visible.lowerBound >= 0, visible.upperBound <= sample.height,
    let frame = RowProfile(sample), let reference = RowProfile(anchor)
  else { return nil }
  var match: Range<Int>?
  let rows = 0..<anchor.height
  for offset in visible.lowerBound...(visible.upperBound - anchor.height) {
    guard let score = frame.score(against: reference, shift: offset, rows: rows, step: 1),
      score <= 0.035
    else { continue }
    guard match == nil else { return nil }
    match = offset..<(offset + anchor.height)
  }
  return match
}
