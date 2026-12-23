import CoreGraphics

/// A collection on a flat surface can have four different outermost elements.
/// Project the whole selection onto each axis, including empty cells and captions.
struct GroupScan {
  let map: EdgeMap
  let x: Range<Int>
  let y: Range<Int>

  private struct Projection {
    let extent: Range<Int>
    let separated: Bool
  }

  private func blank(_ index: Int, horizontal: Bool, across: Range<Int>) -> Bool {
    map.isBackdrop(
      index, horizontal: horizontal, across: across, reference: (x.lowerBound, y.lowerBound))
  }

  private func project(_ range: Range<Int>, horizontal: Bool, across: Range<Int>) -> Projection? {
    var first: Int?
    var last = 0
    var split: Int?
    let minSpan = max(6, Int(8 * map.scale))
    let separator = max(3, Int(4 * map.scale))
    for i in range where !blank(i, horizontal: horizontal, across: across) {
      if let first {
        if split == nil, last - first >= minSpan, i - last >= separator { split = i }
      } else {
        first = i
      }
      last = i + 1
    }
    guard let first, last - first >= minSpan else { return nil }
    return Projection(extent: first..<last, separated: split.map { last - $0 >= minSpan } ?? false)
  }

  // Only follow a faint, continuous fringe on the moving edge. A solid stroke,
  // an isolated outside speck or a wider obstruction stays a manual cut.
  private func enclosingSpan(
    _ drag: Range<Int>, across: Range<Int>, horizontal: Bool, forward: Bool, adjustable: Bool
  ) -> Range<Int>? {
    let anchor = forward ? drag.lowerBound : drag.upperBound - 1
    guard blank(anchor, horizontal: horizontal, across: across) else { return nil }
    let step = forward ? 1 : -1
    let edge = forward ? drag.upperBound - 1 : drag.lowerBound
    if blank(edge, horizontal: horizontal, across: across) { return drag }
    guard adjustable, !blank(edge - step, horizontal: horizontal, across: across) else {
      return nil
    }
    let limit = horizontal ? map.width : map.height
    for offset in 0...max(1, Int(4 * map.scale)) {
      let line = edge + step * offset
      guard (0..<limit).contains(line) else { return nil }
      if blank(line, horizontal: horizontal, across: across) {
        return forward ? drag.lowerBound..<line : (line + 1)..<drag.upperBound
      }
      guard
        map.isBackdrop(
          line, horizontal: horizontal, across: across,
          reference: (x.lowerBound, y.lowerBound), tolerance: 96)
      else { return nil }
    }
    return nil
  }

  func selection(
    right: Bool, up: Bool, fixedStart: Bool, adjustX: Bool, adjustY: Bool,
    previous: SelectionPreview?, equalMargins: Bool
  ) -> (x: AxisSelection, y: AxisSelection, guide: GroupGuide?)? {
    let minimum = max(12, Int(16 * map.scale))
    guard x.count >= minimum, y.count >= minimum,
      let width = enclosingSpan(
        x, across: y, horizontal: true, forward: right, adjustable: adjustX),
      let height = enclosingSpan(
        y, across: width, horizontal: false, forward: up, adjustable: adjustY),
      let rows = project(height, horizontal: false, across: width),
      let columns = project(width, horizontal: true, across: rows.extent),
      rows.separated || columns.separated
    else { return nil }

    let horizontal = balance(
      columns.extent, inside: x, across: height, horizontal: true, forward: right,
      enabled: adjustX, fixedStart: fixedStart, previous: previous?.x)
    // Check newly exposed corners as well when the horizontal padding grew.
    let span = min(horizontal.first, horizontal.last)..<max(horizontal.first, horizontal.last)
    let vertical = balance(
      rows.extent, inside: y, across: span, horizontal: false, forward: up,
      enabled: adjustY, fixedStart: fixedStart, previous: previous?.y)
    guard !fixedStart, adjustX, adjustY, let mx = horizontal.margin, let my = vertical.margin,
      horizontal.mirrored, vertical.mirrored
    else { return (horizontal, vertical, nil) }

    let bounds = CGRect(
      x: map.points(columns.extent.lowerBound), y: map.points(rows.extent.lowerBound),
      width: map.points(columns.extent.count), height: map.points(rows.extent.count))
    // The smaller starting inset sets the rhythm. Quantize only the optional
    // suggestion, never the two independent first cuts.
    let step = max(1, Int((4 * map.scale).rounded()))
    let margin = max(1, (min(mx, my) + step / 2) / step) * step
    let offer =
      (mx != margin || my != margin)
      && canPad(
        columns.extent, rows.extent, by: margin, inside: span,
        min(vertical.first, vertical.last)..<max(vertical.first, vertical.last))
    let guide = GroupGuide(
      content: bounds, suggestedMargin: offer ? margin : nil,
      equalized: offer && equalMargins)
    guard guide.equalized else { return (horizontal, vertical, guide) }
    func padded(_ content: Range<Int>, forward: Bool) -> AxisSelection {
      let low = content.lowerBound - margin
      let high = content.upperBound + margin
      return AxisSelection(
        first: forward ? low : high, last: forward ? high : low,
        lastEdge: forward ? content.upperBound : content.lowerBound, margin: margin, mirrored: true)
    }
    return (padded(columns.extent, forward: right), padded(rows.extent, forward: up), guide)
  }

  // The mirrored frame is known clear. Check only new strips, including corners.
  private func canPad(
    _ columns: Range<Int>, _ rows: Range<Int>, by margin: Int,
    inside width: Range<Int>, _ height: Range<Int>
  ) -> Bool {
    let xs = (columns.lowerBound - margin)..<(columns.upperBound + margin)
    let ys = (rows.lowerBound - margin)..<(rows.upperBound + margin)
    guard xs.lowerBound >= 0, xs.upperBound <= map.width,
      ys.lowerBound >= 0, ys.upperBound <= map.height
    else { return false }
    for i in xs where !width.contains(i) {
      if !blank(i, horizontal: true, across: ys) { return false }
    }
    for i in ys where !height.contains(i) {
      if !blank(i, horizontal: false, across: xs) { return false }
    }
    return true
  }

  private func balance(
    _ content: Range<Int>, inside drag: Range<Int>, across: Range<Int>,
    horizontal: Bool, forward: Bool, enabled: Bool, fixedStart: Bool, previous: AxisSelection?
  ) -> AxisSelection {
    let a = forward ? drag.lowerBound : drag.upperBound
    let b = forward ? drag.upperBound : drag.lowerBound
    let raw = AxisSelection(first: a, last: b)
    guard enabled else { return raw }
    let sign = forward ? 1 : -1
    let start = forward ? content.lowerBound : content.upperBound
    let end = forward ? content.upperBound : content.lowerBound
    let limit = horizontal ? map.width : map.height
    let gapLimit = Int(64 * map.scale)
    let distance = abs(start - a)
    guard distance <= gapLimit else { return raw }

    // Only an actual neighboring element defines a midpoint. A screen edge does not.
    var margin = distance
    if !fixedStart {
      var gap = distance
      while gap <= gapLimit {
        let i = forward ? start - gap - 1 : start + gap
        guard (0..<limit).contains(i) else { break }
        if !blank(i, horizontal: horizontal, across: across) {
          if abs(distance - gap / 2) <= min(Int(14 * map.scale), gap / 3) { margin = gap / 2 }
          break
        }
        gap += 1
      }
    }
    let first = start - sign * margin
    let target = end + sign * margin
    let held = previous?.lastEdge == end ? Int(5 * map.scale) : 0
    // Allow a loose marquee around a large group without pulling in distant cuts.
    let tolerance = min(Int(128 * map.scale), max(Int(14 * map.scale), content.count / 3)) + held
    guard abs(target - b) <= tolerance else { return raw }
    var room = max(0, (b - end) * sign)
    while room < margin {
      let i = forward ? end + room : end - room - 1
      guard (0..<limit).contains(i), blank(i, horizontal: horizontal, across: across) else {
        return AxisSelection(first: first, last: b, margin: margin, insufficientSpace: room)
      }
      room += 1
    }
    return AxisSelection(first: first, last: target, lastEdge: end, margin: margin, mirrored: true)
  }
}
