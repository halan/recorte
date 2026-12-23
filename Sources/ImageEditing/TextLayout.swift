import CoreGraphics

/// Local OCR supplies geometry in image points. No recognized text needs to be kept.
package struct TextLayout: Sendable {
  package struct Line: Sendable {
    let words: [CGRect]
    let bounds: CGRect

    package init?(words: [CGRect]) {
      let visible = words.filter { !$0.isEmpty && !$0.isInfinite }.sorted { $0.minX < $1.minX }
      guard !visible.isEmpty else { return nil }
      self.words = visible
      self.bounds = visible.reduce(CGRect.null) { $0.union($1) }
    }

    func word(near x: CGFloat) -> Int {
      func distance(_ rect: CGRect) -> CGFloat { max(0, rect.minX - x, x - rect.maxX) }
      return words.indices.min { distance(words[$0]) < distance(words[$1]) } ?? 0
    }

    func span(_ range: ClosedRange<Int>) -> CGRect {
      let left = words[range.lowerBound].minX
      let right = words[range.upperBound].maxX
      return CGRect(x: left, y: bounds.minY, width: right - left, height: bounds.height)
    }
  }

  let lines: [Line]

  package init(lines: [Line]) {
    self.lines = lines.sorted { $0.bounds.midY > $1.bounds.midY }
  }

  /// Keep neighboring columns and unrelated controls out of a selection.
  package func selection(from start: CGPoint, to end: CGPoint) -> [CGRect] {
    let candidates = lines.filter { line in
      let tolerance = max(2, line.bounds.height * 0.24)
      return line.bounds.insetBy(dx: -tolerance, dy: -tolerance).contains(start)
    }
    guard
      let anchor = candidates.min(by: {
        abs($0.bounds.midY - start.y) < abs($1.bounds.midY - start.y)
      })
    else { return [] }
    let from = anchor.word(near: start.x)
    let anchorBox = anchor.bounds
    let descending = end.y < anchorBox.midY
    let direction: CGFloat = descending ? -1 : 1
    var selected = [anchor]
    for line in descending ? lines : lines.reversed() {
      let box = line.bounds
      let distance = (box.midY - anchorBox.midY) * direction
      guard distance > anchorBox.height * 0.6,
        distance <= (end.y - anchorBox.midY) * direction + box.height * 0.45,
        min(box.maxX, anchorBox.maxX) > max(box.minX, anchorBox.minX)
      else { continue }
      let previous = selected.last!.bounds
      let spacing = (box.midY - previous.midY) * direction
      guard spacing >= min(previous.height, box.height) * 0.6 else { continue }
      guard spacing <= max(previous.height, box.height) * 2.4 else { break }
      selected.append(line)
    }
    let to = selected.last!.word(near: end.x)
    if selected.count == 1 {
      return [anchor.span(min(from, to)...max(from, to))]
    }
    return selected.enumerated().map { index, line in
      let last = line.words.count - 1
      if index == 0 { return line.span(descending ? from...last : 0...from) }
      if index == selected.count - 1 { return line.span(descending ? 0...to : to...last) }
      return line.bounds
    }
  }
}

package protocol TextLayoutDetecting: Sendable {
  func layout(of source: CGImage, displayedAt size: CGSize) throws -> TextLayout
}

package enum MarkerMode: String, Codable, CaseIterable, Sendable {
  case text, straight, freehand

  package func resolved(hasText: Bool, shift: Bool, option: Bool) -> Self {
    if option { return .freehand }
    if shift { return .straight }
    return self == .text && !hasText ? .freehand : self
  }
}
