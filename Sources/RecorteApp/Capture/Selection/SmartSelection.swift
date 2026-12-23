import AppKit
import Capture
import MacAdapters

/// One selector per display. Keep the snapshot's text geometry only for this selection.
@MainActor final class SmartSelection {
  private var path = SelectionTargets()
  private var text: [CGRect] = []
  private var ancestors: [CGRect] = []
  private var visual: CGRect?
  private var location: CGPoint?
  private var reading: Task<Void, Never>?
  private var probing: Task<Void, Never>?
  var lookup: ((CGPoint) async -> [CGRect])?
  var current: CGRect? { path.current }
  var hasLevels: Bool { path.hasLevels }

  func configure(display: CGRect, windows: [(pid_t, CGRect)]) {
    lookup = { point in
      let global = CGPoint(x: display.minX + point.x, y: display.maxY - point.y)
      guard let hit = windows.first(where: { $0.1.contains(global) }) else { return [] }
      return await SelectionGeometryReader.ancestors(pid: hit.0, point: global, display: display)
    }
  }

  func clear(reset: Bool = false) {
    probing?.cancel()
    location = nil
    path = SelectionTargets()
    ancestors = []
    visual = nil
    if reset {
      reading?.cancel()
      reading = nil
      text = []
    }
  }

  func hover(_ point: CGPoint, view: RegionView, edges: EdgeMap) {
    if reading == nil, let image = view.snapshot {
      let size = view.bounds.size
      reading = Task(priority: .utility) { [weak self, weak view] in
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        let lines = await SelectionGeometryReader.text(in: image, size: size)
        guard let self, let view, !Task.isCancelled else { return }
        self.text = lines
        self.refresh(view)
      }
    }
    if let location, hypot(point.x - location.x, point.y - location.y) < 3,
      current?.contains(point) == true
    {
      return
    }
    location = point
    probing?.cancel()
    if current?.contains(point) != true {
      ancestors.removeAll()
      visual = nil
      refresh(view)
    }
    probing = Task { [weak self, weak view] in
      try? await Task.sleep(for: .milliseconds(65))
      guard !Task.isCancelled, let self, let view else { return }
      self.visual = edges.object(at: point)
      if self.ancestors.isEmpty { self.refresh(view) }
      let frames = await self.lookup?(point) ?? []
      guard !Task.isCancelled else { return }
      self.ancestors = frames
      self.refresh(view)
    }
  }

  private func refresh(_ view: RegionView) {
    guard let location else { return }
    var candidates = text
    if let visual { candidates.append(visual) }
    path.update(
      at: location, in: view.bounds, candidates: candidates, containers: ancestors,
      scale: view.scale, scrolling: view.scrolling)
    view.needsDisplay = true
  }

  func step(outward: Bool) {
    path.step(outward: outward)
  }

}

extension RegionView {
  var highlighted: CGRect? {
    guard smartEnabled, snapActive, !reviewing, !dragging, box.isEmpty else { return nil }
    return smart.current
  }

  var smartHint: String {
    if scrolling { return L("Click to scroll") }
    return L("Click to capture")
      + (highlighted.map(SelectionTargets.canScroll) == true
        ? "   ·   S " + L("Scrolling Capture") : "")
  }

  func handleTargetKey(_ event: NSEvent) -> Bool {
    guard smartEnabled, !dragging, !reviewing,
      event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
      let target = highlighted
    else { return false }
    switch event.keyCode {
    case 48, 125, 126:
      guard smart.hasLevels else { return false }
      showScrollLimit = false
      smart.step(
        outward: event.keyCode == 126
          || (event.keyCode == 48 && !event.modifierFlags.contains(.shift)))
      needsDisplay = true
      if let selected = highlighted {
        NSAccessibility.post(
          element: self, notification: .announcementRequested,
          userInfo: [
            .announcement: "\(px(selected.width)) × \(px(selected.height)) px   " + smartHint,
            .priority: NSAccessibilityPriorityLevel.medium.rawValue,
          ])
      }
      return true
    case 36, 76:
      acceptSuggestion(target)
      return true
    default:
      guard event.charactersIgnoringModifiers?.lowercased() == "s" else { return false }
      if SelectionTargets.canScroll(target) {
        if scrolling { acceptSuggestion(target) } else { startScroll?(target) }
      } else {
        showScrollLimit = true
        needsDisplay = true
      }
      return true
    }
  }
}
