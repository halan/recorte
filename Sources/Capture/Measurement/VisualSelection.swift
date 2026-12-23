import CoreGraphics

extension EdgeMap {
  package enum Intent {
    /// Favor the actual bounds of the object, including for a drag outside its corners.
    case measure
    /// Permit an intentional cut in the space between objects.
    case crop
    /// The visible bottom is a viewport boundary. The final cut happens after scrolling.
    case scrolling
  }

  /// Compute a proposal without changing the drag. Passing back the previous proposal
  /// keeps the first cut and relaxes the release radius for a previously acquired edge.
  package func preview(
    from start: CGPoint, to end: CGPoint, intent: Intent, previous: SelectionPreview? = nil,
    fixedStart: Bool = false, adjustX: Bool = true, adjustY: Bool = true, equalMargins: Bool = false
  ) -> SelectionPreview {
    if intent == .measure, adjustX, adjustY, !fixedStart,
      let enclosed = enclosedObject(from: start, to: end)
    {
      return enclosed
    }
    let x0 = pixel(start.x, horizontal: true)
    let x1 = pixel(end.x, horizontal: true)
    let y0 = pixel(start.y, horizontal: false)
    let y1 = pixel(end.y, horizontal: false)
    if intent == .crop,
      let group = GroupScan(map: self, x: min(x0, x1)..<max(x0, x1), y: min(y0, y1)..<max(y0, y1))
        .selection(
          right: x1 > x0, up: y1 > y0, fixedStart: fixedStart,
          adjustX: adjustX, adjustY: adjustY, previous: previous, equalMargins: equalMargins)
    {
      return SelectionPreview(
        raw: rect(x0, x1, y0, y1),
        box: rect(group.x.first, group.x.last, group.y.first, group.y.last), x: group.x, y: group.y,
        group: group.guide)
    }
    var exteriorX: AxisSelection?
    var exteriorY: AxisSelection?
    func axis(
      _ horizontal: Bool, _ a: Int, _ b: Int, _ c: Int, _ d: Int,
      _ prior: AxisSelection?
    ) -> AxisSelection {
      let raw = AxisSelection(first: a, last: b)
      guard horizontal ? adjustX : adjustY, abs(a - b) >= max(3, Int(5 * scale)),
        abs(c - d) >= max(3, Int(5 * scale))
      else {
        return raw
      }
      let scan = SideScan(map: self, horizontal: horizontal, cross: min(c, d)...max(c, d))
      let increasing = b > a
      let old = prior.flatMap { ($0.last > $0.first) == increasing ? $0 : nil }
      if intent == .scrolling && !horizontal {
        // The top can be a whitespace band between short lines of text. Scan the
        // selected width instead of demanding a continuous horizontal rule.
        let top = max(a, b)
        let gap = whitespace(around: top, across: min(c, d)..<max(c, d), limit: scan.gapLimit)
        let snapped: Int
        if let gap, abs(top - gap.middle) <= min(scan.radius, gap.length / 3) {
          snapped = gap.lower + gap.length / 2
        } else {
          snapped =
            scan.nearest(
              scan.evidence(at: top, crop: false), to: top, toward: min(a, b),
              holding: increasing ? old?.lastEdge : old?.firstEdge) ?? top
        }
        guard snapped - min(a, b) >= max(3, Int(3 * scale)) else { return raw }
        return increasing
          ? AxisSelection(first: a, last: snapped, lastEdge: snapped == b ? nil : snapped)
          : AxisSelection(first: snapped, last: b, firstEdge: snapped == a ? nil : snapped)
      }
      let firstBand = scan.evidence(at: a, crop: intent != .measure)
      let lastBand = scan.evidence(at: b, crop: intent != .measure)
      if intent == .crop, old?.firstEdge == nil || old?.margin == nil {
        let outside = scan.exteriorMargin(from: a, to: b, firstBand, lastBand, previous: old)
        if horizontal { exteriorX = outside } else { exteriorY = outside }
      }
      let selection = scan.select(
        from: a, to: b, firstBand, lastBand,
        fixedStart: fixedStart, previous: old)
      guard (selection.last - selection.first) * (increasing ? 1 : -1) >= max(3, Int(3 * scale))
      else { return raw }
      return selection
    }
    var x = axis(true, x0, x1, y0, y1, previous?.x)
    var y = axis(false, y0, y1, x0, x1, previous?.y)
    // Require a complete isolated rectangle unless a resize handle locks one axis.
    // A bounded gap on either axis keeps its original midpoint and edge rules.
    if (!adjustX || exteriorX != nil) && (!adjustY || exteriorY != nil) {
      x = exteriorX ?? x
      y = exteriorY ?? y
    }
    func rect(_ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int) -> CGRect {
      CGRect(
        x: points(min(x0, x1)), y: points(min(y0, y1)),
        width: points(abs(x1 - x0)), height: points(abs(y1 - y0)))
    }
    return SelectionPreview(
      raw: rect(x0, x1, y0, y1), box: rect(x.first, x.last, y.first, y.last),
      x: x, y: y)
  }
}

extension EdgeMap {
  private func whitespace(around cut: Int, across columns: Range<Int>, limit: Int) -> PixelGap? {
    guard columns.count >= Int(24 * scale), cut > 0, cut < height else { return nil }
    let inset = max(1, Int(scale * 3))
    let start = columns.lowerBound + inset
    let end = columns.upperBound - inset
    guard start < end else { return nil }
    func empty(_ y: Int) -> Bool {
      for x in stride(from: start + 1, to: end, by: max(1, columns.count / 1000)) {
        if difference(start, x, at: y, horizontal: true) > 36 { return false }
      }
      return true
    }
    var low = cut
    var high = cut
    while low > 0 && cut - low <= limit && empty(low - 1) { low -= 1 }
    while high < height && high - low <= limit && empty(high) { high += 1 }
    guard low > 0, high < height, low < cut, cut < high, high - low <= limit else { return nil }
    return PixelGap(low, high)
  }
}

/// Test a band across each side instead of sampling a corner, where a rounded card
/// or the white space just outside a button often has no contrast at all.
private struct SideScan {
  let map: EdgeMap
  let horizontal: Bool
  let samples: [Int]
  let radius: Int
  let release: Int
  let gapLimit: Int

  init(map: EdgeMap, horizontal: Bool, cross: ClosedRange<Int>) {
    self.map = map
    self.horizontal = horizontal
    let inset = (cross.upperBound - cross.lowerBound) / 6
    let lo = cross.lowerBound + inset
    let hi = min((horizontal ? map.height : map.width) - 1, cross.upperBound - inset - 1)
    let steps = min(24, hi - lo)
    samples = (0...max(0, steps)).map { lo + $0 * (hi - lo) / max(1, steps) }
    radius = max(2, Int(14 * map.scale))
    release = radius + max(2, Int(5 * map.scale))
    gapLimit = max(radius, Int(64 * map.scale))
  }

  struct Evidence {
    let edges: [Int]
    let gap: PixelGap?
    // Keep the outer limit even if a stronger inner stroke wins the ridge vote.
    let outline: ClosedRange<Int>?
  }

  func nearest(_ evidence: Evidence, to value: Int, toward opposite: Int, holding: Int?) -> Int? {
    if let holding, abs(holding - value) <= release, evidence.edges.contains(holding) {
      return holding
    }
    let ordered = evidence.edges.filter { abs($0 - value) <= radius }
      .sorted { abs($0 - value) < abs($1 - value) }
    guard let best = ordered.first else { return nil }
    guard ordered.count > 1 else { return best }
    // At 1× a one-point offset from the midpoint already gives a two-pixel lead.
    // Preserve the manual position at the midpoint and within half a point.
    guard abs(ordered[1] - value) - abs(best - value) > max(1, Int(map.scale)) else { return nil }
    guard best != value, abs(opposite - value) > 2 * radius else { return best }

    // A rough box may land much closer to the *outside* of a neighboring card.
    // Check which boundary faces the surface inside the drag on most scanlines.
    let inward = opposite > value ? 1 : -1
    let reference = value + inward * (radius + 1)
    func supportsInterior(_ edge: Int) -> Bool {
      let inside = inward > 0 ? edge : edge - 1
      let outside = inside - inward
      var matches = 0
      for j in samples {
        let inner = map.difference(reference, inside, at: j, horizontal: horizontal)
        let outer = map.difference(reference, outside, at: j, horizontal: horizontal)
        if inner + 36 < outer { matches += 1 }
      }
      return matches * 5 >= samples.count * 3
    }
    return ordered.first(where: supportsInterior) ?? best
  }

  func evidence(at cursor: Int, crop: Bool) -> Evidence {
    let range = crop ? gapLimit : release
    let lo = max(1, cursor - range)
    let hi = min((horizontal ? map.width : map.height) - 1, cursor + range)
    guard hi >= lo else { return Evidence(edges: [], gap: nil, outline: nil) }
    var edges: [Int] = []
    var outline: ClosedRange<Int>?
    var lastVote = 0
    for boundary in lo...hi {
      var votes = 0
      for j in samples where map.isEdge(boundary, at: j, horizontal: horizontal) {
        votes += 1
      }
      guard votes * 5 >= samples.count * 3 else { continue }
      outline = (outline?.lowerBound ?? boundary)...boundary
      // A one-pixel outline or the two halves of an antialiased edge form one ridge.
      if let last = edges.last, boundary - last <= max(1, Int(map.scale)) {
        if votes > lastVote || (votes == lastVote && abs(cursor - boundary) < abs(cursor - last)) {
          edges[edges.count - 1] = boundary
        } else {
          continue
        }
      } else {
        edges.append(boundary)
      }
      lastVote = votes
    }
    var gap: PixelGap?
    if crop, let lower = edges.last(where: { $0 <= cursor }),
      let upper = edges.first(where: { $0 >= cursor }), upper - lower <= gapLimit
    {
      gap = PixelGap(lower, upper)
    }
    return Evidence(edges: edges, gap: gap, outline: outline)
  }

  // An isolated card has no second element to bound a gap. Only infer padding
  // when both cuts are outside its outline and the strips share a flat backdrop.
  func exteriorMargin(
    from a: Int, to b: Int, _ start: Evidence, _ end: Evidence, previous: AxisSelection?
  ) -> AxisSelection? {
    let positive = b > a
    let direction = positive ? 1 : -1
    guard let leading = start.outline, let trailingBand = end.outline else { return nil }
    let first = positive ? leading.lowerBound : leading.upperBound
    let last =
      positive
      ? end.gap?.lower ?? trailingBand.upperBound
      : end.gap?.upper ?? trailingBand.lowerBound
    guard (last - first) * direction > radius else { return nil }
    let margin = (first - a) * direction
    let trailing = (b - last) * direction
    if margin == 0 && trailing == 0 {
      return AxisSelection(first: a, last: b, firstEdge: first, lastEdge: last)
    }
    let tolerance = max(radius, 20) + (previous?.lastEdge == last ? release - radius : 0)
    guard margin > 0, margin <= gapLimit / 2, trailing > 0,
      abs(trailing - margin) <= tolerance
    else { return nil }

    let extent = horizontal ? map.width : map.height
    let room = end.gap?.length ?? (positive ? extent - last : last)
    let reference = positive ? a : a - 1
    let width = max(trailing, min(margin, room))
    for j in samples {
      for offset in 0..<width {
        let i = positive ? last + offset : last - 1 - offset
        if map.difference(reference, i, at: j, horizontal: horizontal) > 36 { return nil }
      }
      for offset in 0..<margin {
        let i = positive ? first - 1 - offset : first + offset
        if map.difference(reference, i, at: j, horizontal: horizontal) > 36 { return nil }
      }
    }
    guard room >= margin else {
      return AxisSelection(first: a, last: b, margin: margin, insufficientSpace: room)
    }
    return AxisSelection(
      first: a, last: last + direction * margin, lastEdge: last, margin: margin, mirrored: true)
  }

  func select(
    from a: Int, to b: Int, _ firstBand: Evidence, _ lastBand: Evidence, fixedStart: Bool,
    previous: AxisSelection?
  ) -> AxisSelection {
    let positive = b > a
    let direction = positive ? 1 : -1
    var first = a
    var firstEdge: Int?
    var margin: Int?
    if let stored = previous, let stable = stored.firstEdge, !fixedStart || stored.first == a {
      // Keep the anchor while the opposite side travels over different content.
      firstEdge = stable
      first = stored.first
      margin = stored.margin
    } else if let gap = firstBand.gap,
      fixedStart || abs(a - gap.middle) <= min(radius, gap.length / 3)
    {
      firstEdge = positive ? gap.upper : gap.lower
      first = fixedStart ? a : gap.cut(keeping: gap.length / 2, nextToLower: !positive)!
      margin = abs(first - firstEdge!)
    } else if !fixedStart {
      firstEdge = nearest(firstBand, to: a, toward: b, holding: nil)
      first = firstEdge ?? a
    }
    if let margin, let firstEdge, (b - firstEdge) * direction > 0 {
      // Once a margin exists, no other rule (nearest edge, clamping or midpoint)
      // may replace it on the opposite side.
      if let gap = lastBand.gap,
        positive ? gap.lower > firstEdge : gap.upper < firstEdge
      {
        let edge = positive ? gap.lower : gap.upper
        guard let target = gap.cut(keeping: margin, nextToLower: positive) else {
          return AxisSelection(
            first: first, last: b, firstEdge: firstEdge, margin: margin,
            insufficientSpace: gap.length)
        }
        let tolerance = previous?.lastEdge == edge ? release : radius
        if abs(b - target) <= tolerance {
          return AxisSelection(
            first: first, last: target, firstEdge: firstEdge, lastEdge: edge,
            margin: margin, mirrored: true)
        }
      }
      return AxisSelection(first: first, last: b, firstEdge: firstEdge, margin: margin)
    }
    let lastEdge = nearest(lastBand, to: b, toward: a, holding: previous?.lastEdge)
    return AxisSelection(
      first: first, last: lastEdge ?? b, firstEdge: firstEdge,
      lastEdge: lastEdge, margin: margin)
  }
}
