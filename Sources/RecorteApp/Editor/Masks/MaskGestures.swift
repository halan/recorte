import AppKit
import Capture
import ImageEditing

extension Canvas {
  private var maskBounds: CGRect { CGRect(origin: .zero, size: source.size) }

  private func mask(at point: CGPoint) -> Int? {
    marks.indices.reversed().first { marks[$0].tool.isMask && marks[$0].extent.contains(point) }
  }

  private func grip(at p: CGPoint) -> (Int, SelectionGrip)? {
    guard selectedMasks.count == 1, let i = selectedMasks.first else { return nil }
    let rect = marks[i].extent
    let halo = min(6 / zoom, min(rect.width, rect.height) / 3)
    for grip in SelectionGrip.allCases {
      let anchor = grip.point(in: rect)
      if max(abs(p.x - anchor.x), abs(p.y - anchor.y)) <= halo { return (i, grip) }
    }
    return nil
  }

  func maskHover(_ p: CGPoint, modifiers: NSEvent.ModifierFlags) {
    guard tool.isMask || tool == .select, !dragging else { return }
    masks.lastPoint = p
    let previous = masks.target
    masks.target = nil
    defer {
      if previous != masks.target { publishMasks() }
    }
    guard maskBounds.contains(p) else {
      NSCursor.arrow.set()
      return
    }
    let manual = tool.isMask && modifiers.contains(.option)
    if !manual, grip(at: p) != nil {
      NSCursor.crosshair.set()
    } else if !manual, mask(at: p) != nil {
      NSCursor.openHand.set()
    } else if tool.isMask {
      if masks.snap && !manual { masks.target = masks.hit(at: p) }
      if masks.target != nil { NSCursor.pointingHand.set() } else { NSCursor.crosshair.set() }
    } else {
      NSCursor.arrow.set()
    }
  }

  func startMask(_ event: NSEvent) -> Bool {
    guard tool.isMask || tool == .select else { return false }
    let p = point(event)
    masks.resetPreview()
    let additive = event.modifierFlags.contains(.shift)
    let free = event.modifierFlags.contains(.option)
    if let (index, grip) = grip(at: p) {
      masks.gesture = .resize(index, grip, marks[index].extent, p)
      return true
    }
    if !(tool.isMask && free), let index = mask(at: p) {
      var selection = masks.selection
      if additive {
        if !selection.insert(index).inserted { selection.remove(index) }
      } else if !selection.contains(index) {
        selection = [index]
      }
      selectMasks(selection)
      masks.gesture = .move(p)
      return true
    }
    guard tool.isMask else { return false }
    if !additive { selectMasks([]) }
    let found = masks.snap && !free ? masks.hit(at: p) : nil
    masks.gesture = .draw(MaskGeometry.dragOrigin(p, scale: imageScale), found, additive: additive)
    masks.target = found
    publishMasks()
    return true
  }

  func dragMask(_ proposed: CGPoint, modifiers: NSEvent.ModifierFlags) {
    masks.lastPoint = proposed
    let scale = imageScale
    let p = CGPoint(
      x: min(source.size.width, max(0, (proposed.x * scale).rounded() / scale)),
      y: min(source.size.height, max(0, (proposed.y * scale).rounded() / scale)))
    let snapping = masks.snap && !modifiers.contains(.option)
    switch masks.gesture {
    case .draw(let a, let hit, _):
      guard hypot(p.x - a.x, p.y - a.y) * zoom >= 3 else {
        masks.manual = nil
        masks.proposal = nil
        masks.target = snapping ? hit : nil
        needsDisplay = true
        return
      }
      masks.target = nil
      masks.manual = CGRect(x: a.x, y: a.y, width: p.x - a.x, height: p.y - a.y).standardized
      masks.proposal =
        snapping
        ? masks.map?.preview(
          from: a, to: p, intent: .measure,
          previous: masks.proposal) : nil
    case .move(let last):
      let dx = ((p.x - last.x) * scale).rounded() / scale
      let dy = ((p.y - last.y) * scale).rounded() / scale
      if dx != 0 || dy != 0 { translateMasks(CGPoint(x: dx, y: dy), dragging: true) }
      masks.gesture = .move(p)
    case .resize(let index, let grip, let rect, let origin):
      guard marks.indices.contains(index) else { return }
      let delta = CGPoint(x: p.x - origin.x, y: p.y - origin.y)
      guard masks.checkpointed || hypot(delta.x, delta.y) * scale >= 1 else { return }
      let raw = grip.resize(rect, by: delta, in: maskBounds)
      let handle = grip.point(in: raw)
      let x = handle.x == raw.minX
      let y = handle.y == raw.minY
      let from = CGPoint(x: x ? raw.maxX : raw.minX, y: y ? raw.maxY : raw.minY)
      let to = CGPoint(x: x ? raw.minX : raw.maxX, y: y ? raw.minY : raw.maxY)
      masks.proposal =
        snapping
        ? masks.map?.preview(
          from: from, to: to, intent: .measure,
          previous: masks.proposal, fixedStart: true, adjustX: handle.x != raw.midX,
          adjustY: handle.y != raw.midY) : nil
      guard
        let box = MaskGeometry.cover(masks.proposal?.box ?? raw, size: source.size, scale: scale),
        box != marks[index].extent
      else { return }
      checkpointGesture()
      marks[index].a = box.origin
      marks[index].b = CGPoint(x: box.maxX, y: box.maxY)
      masks.matches = []
    case nil: return
    }
    publishMasks()
  }

  func finishMask() {
    defer {
      masks.resetPreview()
      publishMasks()
    }
    guard case .draw(_, let hit, let additive) = masks.gesture else { return }
    let box = masks.proposal?.box ?? masks.manual ?? masks.target?.box
    guard let box, box.width * imageScale >= 1, box.height * imageScale >= 1 else { return }
    let clicked = masks.manual == nil ? hit : nil
    applyMasks(
      [box], kind: tool, additive: additive,
      sensitive: clicked?.sensitive ?? false, relatedText: clicked?.matches ?? [])
  }
}
