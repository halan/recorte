import CoreGraphics

/// A single drag update in display points. The caller owns the frozen map,
/// window events, option-key suspension and the previous proposal.
package struct SelectionDrag {
  package private(set) var box: CGRect
  package private(set) var proposal: SelectionPreview?

  package init(
    point: CGPoint, start: CGPoint, original: CGRect, current: CGRect, bounds: CGRect,
    scale: CGFloat, activeGrip: SelectionGrip? = nil, moving: Bool = false,
    ratio: CGFloat? = nil, fixed: CGSize? = nil, ruler: Bool = false,
    cropping: Bool = false, scrolling: Bool = false, shift: Bool = false,
    edges: EdgeMap? = nil, prior: SelectionPreview? = nil, equalMargins: Bool = false
  ) {
    box = current
    var p = point
    let delta = CGPoint(x: p.x - start.x, y: p.y - start.y)
    let previous = prior

    if let activeGrip {
      if let ratio {
        box = activeGrip.constrainedResize(original, by: delta, ratio: ratio, in: bounds)
      } else {
        box = activeGrip.resize(original, by: delta, in: bounds)
        guard let edges else { return }
        let grip = activeGrip.point(in: box)
        let lowerX = grip.x == box.minX
        let lowerY = grip.y == box.minY
        let preview = edges.preview(
          from: CGPoint(x: lowerX ? box.maxX : box.minX, y: lowerY ? box.maxY : box.minY),
          to: CGPoint(x: lowerX ? box.minX : box.maxX, y: lowerY ? box.minY : box.maxY),
          intent: .crop, previous: previous, fixedStart: true,
          adjustX: grip.x != box.midX, adjustY: grip.y != box.midY)
        proposal = preview
        box = preview.box
      }
      return
    }
    if moving {
      box = placeSelection(original.offsetBy(dx: delta.x, dy: delta.y), in: bounds, scale: scale)
      return
    }
    if ruler && !cropping && shift {
      let anchor = edges?.snap(start) ?? start
      if let edges { p = edges.snap(p) }
      if abs(p.x - anchor.x) > abs(p.y - anchor.y) { p.y = anchor.y } else { p.x = anchor.x }
      box =
        CGRect(x: anchor.x, y: anchor.y, width: p.x - anchor.x, height: p.y - anchor.y).standardized
      return
    }
    if let ratio, fixed == nil, delta != .zero {
      let proposed = CGRect(x: 0, y: 0, width: abs(delta.x), height: abs(delta.y))
      box = proportionalBox(
        proposed, ratio: ratio, anchor: start,
        xDirection: delta.x < 0 ? -1 : 1, yDirection: delta.y < 0 ? -1 : 1, bounds: bounds)
      return
    }
    if shift, fixed == nil {
      let side = min(
        max(abs(p.x - start.x), abs(p.y - start.y)),
        p.x < start.x ? start.x : bounds.width - start.x,
        p.y < start.y ? start.y : bounds.height - start.y)
      p = CGPoint(
        x: start.x + (p.x < start.x ? -side : side), y: start.y + (p.y < start.y ? -side : side))
    }
    if let fixed {
      guard fixed.width <= bounds.width, fixed.height <= bounds.height else { return }
      box = placeSelection(
        CGRect(
          origin: CGPoint(
            x: p.x - fixed.width / 2,
            y: p.y - fixed.height / 2), size: fixed), in: bounds)
      return
    }
    let raw = CGRect(x: start.x, y: start.y, width: p.x - start.x, height: p.y - start.y)
      .standardized
    if !shift, let edges {
      let preview = edges.preview(
        from: start, to: p,
        intent: ruler && !cropping ? .measure : (scrolling ? .scrolling : .crop),
        previous: previous, equalMargins: equalMargins)
      proposal = preview
      box = preview.box
    } else {
      box = raw
    }
  }
}
