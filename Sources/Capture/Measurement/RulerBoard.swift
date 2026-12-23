import CoreGraphics

/// Coordinates are display points, including fractional points on Retina.
package enum RulerMark: Equatable {
  case object(CGRect)
  case distance(CGRect)
  case guide(horizontal: Bool, position: CGFloat)

  package static func held(
    _ gap: GapMeasurement, horizontal: Bool, at point: CGPoint, scale: CGFloat
  ) -> Self? {
    guard let span = horizontal ? gap.horizontal : gap.vertical, scale > 0 else { return nil }
    let start = CGFloat(span.lower) / scale
    let length = CGFloat(span.length) / scale
    return .distance(
      horizontal
        ? CGRect(x: start, y: point.y, width: length, height: 0)
        : CGRect(x: point.x, y: start, width: 0, height: length))
  }
}

package struct RulerBoard {
  package private(set) var marks = [RulerMark]()
  private var history = [[RulerMark]]()
  package init() {}

  private mutating func update(_ next: [RulerMark]) {
    guard next != marks else { return }
    if history.count == 100 { history.removeFirst() }
    history.append(marks)
    marks = next
  }

  package mutating func add(_ mark: RulerMark) {
    if !marks.contains(mark) { update(marks + [mark]) }
  }

  package mutating func toggleGuide(horizontal: Bool, position: CGFloat) {
    let guide = RulerMark.guide(horizontal: horizontal, position: position)
    if marks.contains(guide) { update(marks.filter { $0 != guide }) } else { add(guide) }
  }

  package mutating func undo() {
    if let last = history.popLast() { marks = last }
  }

  package mutating func clear() { update([]) }

  package func guides(horizontal: Bool, in range: ClosedRange<CGFloat>) -> [CGFloat] {
    marks.compactMap { mark -> CGFloat? in
      guard case .guide(let axis, let value) = mark, horizontal == axis, range.contains(value)
      else { return nil }
      return value
    }.sorted()
  }

  package func nearestGuide(at point: CGPoint, radius: CGFloat = 4) -> RulerMark? {
    var closest: RulerMark?
    var best = radius
    for case .guide(let horizontal, let position) in marks {
      let distance = abs((horizontal ? point.y : point.x) - position)
      if distance <= best {
        closest = .guide(horizontal: horizontal, position: position)
        best = distance
      }
    }
    return closest
  }

  package mutating func move(_ guide: RulerMark, to position: CGFloat) {
    guard case .guide(let horizontal, _) = guide, let index = marks.firstIndex(of: guide) else {
      return
    }
    let replacement = RulerMark.guide(horizontal: horizontal, position: position)
    guard !marks.contains(replacement) else { return }
    var next = marks
    next[index] = replacement
    update(next)
  }
}

extension RulerBoard {
  package var objects: [CGRect] {
    marks.compactMap {
      guard case .object(let rect) = $0, !rect.isEmpty else { return nil }
      return rect
    }
  }

  /// Resolve overlaps in drawing order. A release outside the fitted object
  /// should still let Return capture the last measurement.
  package func object(at point: CGPoint?) -> CGRect? {
    let boxes = objects
    if let point, let hit = boxes.last(where: { $0.contains(point) }) { return hit }
    return boxes.last
  }

  package func captureRects(at point: CGPoint?, all: Bool, padding: CGFloat, in bounds: CGRect)
    -> [CGRect]
  {
    let selected = all ? objects : object(at: point).map { [$0] } ?? []
    return selected.compactMap { box in
      guard bounds.contains(box) else { return nil }
      let padded = box.insetBy(dx: -padding, dy: -padding)
      return padding > 0 && bounds.contains(padded) ? padded : box
    }
  }
}
