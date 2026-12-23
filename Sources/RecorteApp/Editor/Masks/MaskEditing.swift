import AppKit
import Capture
import ImageEditing
import MacAdapters

extension Canvas {
  var imageScale: CGFloat { source.pixelScale }

  var selectedMasks: [Int] {
    masks.selection.filter { marks.indices.contains($0) && marks[$0].tool.isMask }.sorted()
  }

  func publishMasks() {
    let selection = selectedMasks
    let effects = Set(selection.map { marks[$0].tool })
    masks.changed?(
      MaskControls(
        count: selection.count, matches: masks.matches.count,
        loading: masks.loading, snapping: masks.snap,
        effect: effects.count == 1 ? effects.first : nil,
        sensitive: masks.sensitive || masks.target?.sensitive == true))
    needsDisplay = true
  }

  func selectMasks(_ indices: Set<Int>) {
    selected = nil
    masks.selection = indices
    let selection = selectedMasks
    masks.matches = selection.count == 1 ? remainingMatches(for: selection[0]) : []
    masks.sensitive = selection.contains { marks[$0].sensitive }
    publishMasks()
  }

  func clearSelection() {
    selected = nil
    masks.clear()
    publishMasks()
  }

  func selectAllMasks() {
    selectMasks(Set(marks.indices.filter { marks[$0].tool.isMask }))
  }

  private func remainingMatches(for index: Int) -> [CGRect] {
    marks[index].relatedText.filter { rect in
      !marks.contains { $0.tool.isMask && $0.extent.contains(rect) }
    }
  }

  func protect(_ box: CGRect, id: UUID = UUID()) {
    if let layer = marks.last(where: { $0.tool == .image && $0.extent.contains(box) }) {
      let frame = layer.extent
      let relative = box.offsetBy(dx: -frame.minX, dy: -frame.minY)
        .applying(CGAffineTransform(scaleX: 1 / frame.width, y: 1 / frame.height))
      coverage.protect(relative, id: id, owner: layer.id)
    } else {
      coverage.protect(box, id: id)
    }
  }

  func pendingTargets(in crop: CGRect? = nil) -> [MaskCoverage.Target] {
    let output = CGRect(origin: .zero, size: source.size)
    var images = [UUID: CGRect]()
    for mark in marks where mark.tool == .image { images[mark.id] = mark.extent }
    return coverage.pending(
      covers: marks.filter { $0.tool.isMask }.map(\.extent),
      images: images, output: crop?.intersection(output) ?? output)
  }

  var pendingRegions: [CGRect] {
    pendingTargets().reduce(into: []) { regions, target in
      if !regions.contains(target.region) { regions.append(target.region) }
    }
  }

  var unreviewedSensitiveMask: Int? {
    guard !pendingTargets().isEmpty else { return nil }
    return marks.indices.first { marks[$0].sensitive && marks[$0].tool.isMask }
  }

  func skipMatches() {
    let dismissed = masks.matches
    coverage.dismiss(Set(pendingTargets().filter { dismissed.contains($0.region) }.map(\.id)))
    for i in marks.indices where !marks[i].relatedText.isEmpty {
      marks[i].relatedText.removeAll { dismissed.contains($0) }
    }
    masks.matches = []
    publishMasks()
  }

  func revealNextMatch() {
    guard !masks.matches.isEmpty else { return }
    let next = masks.matches.removeFirst()
    masks.matches.append(next)
    let position = CGRect(
      x: area.minX + next.midX * zoom - visibleRect.width / 2,
      y: area.minY + next.midY * zoom - visibleRect.height / 2,
      width: visibleRect.width, height: visibleRect.height)
    scrollToVisible(position.intersection(bounds))
    needsDisplay = true
  }

  @discardableResult
  func applyMasks(
    _ boxes: [CGRect], kind: AnnotationTool, additive: Bool = false,
    sensitive: Bool = false, relatedText: [CGRect] = [], trackTargets: Bool = true,
    selectAdded: Bool = true
  ) -> Bool {
    guard kind.isMask else { return false }
    let regions = boxes.compactMap { MaskGeometry.cover($0, size: source.size, scale: imageScale) }
    guard !regions.isEmpty else { return false }
    checkpoint()
    if sensitive && trackTargets {
      for region in regions + relatedText { protect(region) }
    }
    var selection = additive ? masks.selection : []
    for box in regions {
      selection.insert(marks.count)
      marks.append(
        Mark(
          tool: kind, a: box.origin, b: CGPoint(x: box.maxX, y: box.maxY),
          weight: weight, filterLevel: kind == .blackout ? nil : weight * 18, sensitive: sensitive,
          relatedText: relatedText))
    }
    if selectAdded {
      selectMasks(selection)
    } else {
      needsDisplay = true
    }
    return true
  }

  func applyMatches() {
    guard let first = selectedMasks.last, !masks.matches.isEmpty else { return }
    applyMasks(
      masks.matches, kind: marks[first].tool, additive: true, sensitive: marks[first].sensitive,
      trackTargets: false)
  }

  func changeMaskEffect(to kind: AnnotationTool) {
    let indices = selectedMasks
    guard kind.isMask, !indices.isEmpty, indices.contains(where: { marks[$0].tool != kind }) else {
      return
    }
    checkpoint()
    for i in indices {
      marks[i].tool = kind
      marks[i].filterLevel = kind == .blackout ? nil : weight * 18
      marks[i].effect = nil
      marks[i].sampleOrigin = .zero
      marks[i].weight = weight
    }
    publishMasks()
  }

  func checkpointGesture() {
    if !masks.checkpointed {
      checkpoint()
      masks.checkpointed = true
    }
  }

  func translateMasks(_ movement: CGPoint, dragging: Bool) {
    let indices = selectedMasks
    let delta = MaskGeometry.translation(
      of: indices.map { marks[$0].extent }, by: movement, size: source.size)
    guard !indices.isEmpty, delta != .zero else { return }
    if dragging { checkpointGesture() } else { checkpoint() }
    for i in indices { marks[i].translate(delta.x, delta.y) }
    masks.matches = []
    publishMasks()
  }

  func handleMaskKey(_ event: NSEvent) -> Bool {
    let indices = selectedMasks
    guard !indices.isEmpty else { return false }
    switch event.keyCode {
    case 51, 117:
      checkpoint()
      for i in indices.reversed() { marks.remove(at: i) }
      clearSelection()
    case 53: clearSelection()
    case 123...126:
      let step: CGFloat = (event.modifierFlags.contains(.shift) ? 10 : 1) / imageScale
      translateMasks(
        CGPoint(
          x: event.keyCode == 123 ? -step : event.keyCode == 124 ? step : 0,
          y: event.keyCode == 125 ? -step : event.keyCode == 126 ? step : 0), dragging: false)
    default: return false
    }
    return true
  }
}
