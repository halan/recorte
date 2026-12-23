import AppKit

struct PreviewStack: Equatable {
  static let symbol = "rectangle.inset.bottomleft.filled"
  static let maximumOverlap = 20
  static let defaultWidth: CGFloat = 216
  static let widths: ClosedRange<Double> = 162...324
  let size: CGSize
  let right: Bool
  let overlap: Int

  init(scale: CGFloat, right: Bool, overlap: Int) {
    let scale = max(0.75, min(1.5, scale))
    size = CGSize(width: (Self.defaultWidth * scale).rounded(), height: (136 * scale).rounded())
    self.right = right
    self.overlap = min(Self.maximumOverlap, max(0, overlap))
  }

  init(defaults: UserDefaults = .standard) {
    self.init(
      scale: defaults.object(forKey: "previewScale") as? Double ?? 1,
      right: defaults.bool(forKey: "previewRight"),
      overlap: defaults.bool(forKey: "previewOverlapDisabled")
        ? 0 : defaults.object(forKey: "previewOverlapPercent") as? Int ?? Self.maximumOverlap)
  }

  static let tabHeight: CGFloat = 36
  static let restoreTravel = tabHeight / 2

  /// Side docks constrain the horizontal position. A bottom Dock sits behind the tab.
  static func tabFrame(for card: CGRect, display: CGRect, visible: CGRect) -> CGRect {
    let width = min(card.width, visible.width)
    return CGRect(
      x: min(max(card.minX, visible.minX), visible.maxX - width), y: display.minY,
      width: width, height: tabHeight)
  }

  static func layoutFrame(on screen: NSScreen) -> CGRect {
    layoutFrame(display: screen.frame, visible: screen.visibleFrame)
  }

  static func layoutFrame(display: CGRect, visible: CGRect) -> CGRect {
    let bottom = max(visible.minY + 18, display.minY + 100)
    return CGRect(
      x: visible.minX + 22, y: bottom - 18,
      width: visible.width - 44, height: visible.maxY - bottom + 18)
  }

  /// Only the available height determines how many cards are visible.
  func frames(count: Int, in frame: CGRect) -> [CGRect] {
    let area = frame.insetBy(dx: 18, dy: 18)
    let pitch = size.height + (overlap == 0 ? 8 : -floor(size.height * CGFloat(overlap) / 100))
    let rows = max(1, 1 + Int(floor((area.height - size.height) / pitch)))
    let x = right ? area.maxX - size.width : area.minX
    return (0..<min(count, rows)).map { row in
      CGRect(origin: CGPoint(x: x, y: area.minY + CGFloat(row) * pitch), size: size)
    }
  }

  func placements<Item>(oldestFirst items: [Item], in frame: CGRect) -> [(item: Item, frame: CGRect?)] {
    let slots = frames(count: items.count, in: frame)
    return items.reversed().enumerated().map { index, item in
      (item, index < slots.count ? slots[index] : nil)
    }
  }
}

extension AppController {
  func hidePreviews(from source: OverlayPanel, origin: CGPoint) {
    source.setFrameOrigin(origin)
    guard let screen = source.screen else { return }
    let stack = previews.filter { !$0.pinned && !$0.departing && $0.stackScreen == screen }
    guard !stack.contains(where: { $0.tucked || $0.exporting || $0.swipeOrigin != nil }) else { return }
    for panel in stack {
      parkPreview(panel, on: screen, reason: .hidden)
    }
  }

  private func parkPreview(_ panel: OverlayPanel, on screen: NSScreen, reason: OverlayPanel.Pause) {
    if hoveredPreview === panel { hoveredPreview = nil }
    panel.finishFlight()
    panel.settleSlide()
    panel.idleSeconds = 0
    panel.pause = (reason, screen)
    panel.orderOut(nil)
  }

  func hoverPreview(_ panel: OverlayPanel, inside: Bool) {
    if inside {
      guard panel.isVisible, !panel.queued, !panel.tucked, !panel.pinned, !panel.departing,
        !panel.exporting, panel.swipeOrigin == nil
      else { return }
      hoveredPreview = panel
    } else {
      guard hoveredPreview === panel else { return }
      hoveredPreview = nil
    }
    restorePreviewOrder(on: panel.screen)
  }

  /// Keep the newest panel above its older neighbors. Hover changes only
  /// the window order, never the array used for history, saving or layout.
  func restorePreviewOrder(on screen: NSScreen?) {
    var stack = previews.filter {
      $0.isVisible && !$0.pinned && !$0.tucked && !$0.queued && !$0.departing && $0.screen == screen
    }
    if let hoveredPreview, let index = stack.firstIndex(of: hoveredPreview) {
      stack.append(stack.remove(at: index))
    }
    guard let top = stack.last else { return }
    top.orderFrontRegardless()
    for (lower, upper) in zip(stack, stack.dropFirst()).reversed() {
      lower.order(.below, relativeTo: upper.windowNumber)
    }
  }

  func arrangePreviews(animated: Bool = false) {
    let layout = PreviewStack()
    for screen in NSScreen.screens {
      if previews.contains(where: { $0.tucked && $0.screen == screen }) { continue }
      let panels = previews.filter {
        !$0.pinned && !$0.tucked && !$0.departing && !$0.hiddenByUser && $0.stackScreen == screen
      }
      let area = PreviewStack.layoutFrame(on: screen)
      for (panel, target) in layout.placements(oldestFirst: panels, in: area) {
        guard !panel.exporting, panel.swipeOrigin == nil else { continue }
        guard let target else {
          if !panel.queued { parkPreview(panel, on: screen, reason: .overflow) }
          continue
        }
        if panel.frame.size != target.size
          || (panel.slideDestination ?? panel.frame.origin) != target.origin
        {
          panel.finishFlight()
          if animated && panel.isVisible && panel.frame.size == target.size {
            panel.slide(to: target.origin, opacity: 1, motion: .stack)
          } else {
            panel.settleSlide()
            panel.setFrame(target, display: true)
          }
        }
        if panel.queued {
          panel.pause = nil
          panel.orderFrontRegardless()
        }
      }
      restorePreviewOrder(on: screen)
    }
  }

  func applicationDidChangeScreenParameters(_ notification: Notification) {
    for panel in previews where panel.tucked && panel.isVisible {
      guard let screen = panel.screen, let card = panel.expandedFrame else { continue }
      panel.settleSlide()
      panel.setFrame(
        PreviewStack.tabFrame(for: card, display: screen.frame, visible: screen.visibleFrame),
        display: true)
    }
    arrangePreviews()
  }
}
