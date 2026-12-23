import CoreGraphics

/// Top-down, half-open pixel boundaries in the assembled document.
package struct ScrollCuts {
  package enum Boundary { case start, end }
  package struct Proposal: Equatable {
    package let row: Int
    package let margin: Int?
    package let available: Int?
    package var mirrored: Bool { margin != nil && available != nil && available! >= margin! }
  }

  private var empty: [Bool]
  private let maximumGap: Int
  package private(set) var start: Int
  package private(set) var end: Int
  package var range: Range<Int> { start..<end }

  package init(empty: [Bool], scale: CGFloat) {
    self.empty = empty
    maximumGap = max(1, Int(64 * scale))
    start = 0
    end = empty.count
  }

  package func clear(at row: Int) -> Bool {
    row > 0 && row < empty.count && empty[row - 1] && empty[row]
  }

  package var firstMargin: Int? {
    var row = start
    while row < end && row - start <= maximumGap && empty[row] { row += 1 }
    guard row > start, row < end, row - start <= maximumGap else { return nil }
    return row - start
  }

  package func propose(_ raw: Int, boundary: Boundary, snapping: Bool) -> Proposal {
    let lower = boundary == .start ? 0 : start + 1
    let upper = boundary == .start ? end - 1 : empty.count
    let row = min(upper, max(lower, raw))
    let manual = Proposal(row: row, margin: nil, available: nil)
    guard snapping, row > 0, row < empty.count, empty[row - 1], empty[row] else { return manual }
    var a = row
    var b = row
    while a > 0 && row - a <= maximumGap && empty[a - 1] { a -= 1 }
    while b < empty.count && b - row <= maximumGap && empty[b] { b += 1 }
    guard a > 0, b < empty.count, let gap = PixelGap(a, b), gap.length <= maximumGap
    else { return manual }
    if boundary == .end, let margin = firstMargin {
      guard a > start else { return manual }
      let target = gap.cut(keeping: margin, nextToLower: true)
      return Proposal(row: target ?? row, margin: margin, available: gap.length)
    }
    let target = boundary == .start ? gap.upper - gap.length / 2 : gap.middle
    return (lower...upper).contains(target)
      ? Proposal(row: target, margin: nil, available: gap.length) : manual
  }

  package mutating func set(_ row: Int, boundary: Boundary) {
    guard !empty.isEmpty else { return }
    let value = propose(row, boundary: boundary, snapping: false).row
    if boundary == .start { start = value } else { end = value }
  }

  /// Keep both cuts on the same content after a local seam adjustment.
  package mutating func realign(empty rows: [Bool], at join: Int) {
    let delta = rows.count - empty.count
    empty = rows
    if start >= join { start += delta }
    if end > join { end += delta }
    start = max(0, min(start, rows.count - 1))
    end = min(rows.count, max(start + 1, end))
  }
}
