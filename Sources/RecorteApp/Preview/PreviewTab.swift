import AppKit

/// Show the size of the parked stack without exposing any of its pixels.
final class TabHandle: NSView {
  var count = 1
  override func draw(_ dirtyRect: NSRect) {
    let strong = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    let title = NSAttributedString(
      string: String(count),
      attributes: [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor.labelColor,
      ])
    let center = bounds.midX, y = bounds.midY
    let width = title.size().width
    title.draw(at: CGPoint(x: center - width / 2, y: y - title.size().height / 2))
    let path = NSBezierPath()
    let x = center - width / 2 - 22
    path.appendRoundedRect(CGRect(x: x, y: y - 7, width: 14, height: 10), xRadius: 2, yRadius: 2)
    path.move(to: CGPoint(x: x + 2, y: y + 6))
    path.line(to: CGPoint(x: x + 12, y: y + 6))
    let arrow = center + width / 2 + 14
    path.move(to: CGPoint(x: arrow - 5, y: y - 2))
    path.line(to: CGPoint(x: arrow, y: y + 3))
    path.line(to: CGPoint(x: arrow + 5, y: y - 2))
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.lineWidth = strong ? 2.5 : 1.8
    NSColor.labelColor.setStroke()
    path.stroke()
  }
}

/// A separate hit area keeps the hidden thumbnails from intercepting desktop clicks.
final class PreviewTab: NSView {
  // Keep the small restore target above the Dock and menus, below the system pointer.
  static let windowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)) - 3)

  let restore: () -> Void
  private var down: CGPoint?
  private var dragged = false
  private static let radius: CGFloat = 18
  private let material = PreviewTab.makeMaterial()
  private let handle = TabHandle()

  init(thumbnail: CGSize, count: Int = 1, restore: @escaping () -> Void) {
    self.restore = restore
    super.init(frame: CGRect(origin: .zero, size: thumbnail))
    wantsLayer = true
    clipsToBounds = true
    handle.count = count
    setAccessibilityValue(String(count))
    addSubview(material)
    addSubview(handle, positioned: .above, relativeTo: material)
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(L("Restore previews"))
    toolTip = L("Restore previews")
  }

  private static func makeMaterial() -> NSView {
    #if compiler(>=6.2)
      if #available(macOS 26.0, *) {
        let glass = NSGlassEffectView()
        glass.style = .clear
        glass.cornerRadius = radius
        return glass
      }
    #endif
    let blur = NSVisualEffectView()
    blur.material = .hudWindow
    blur.blendingMode = .behindWindow
    blur.state = .active
    blur.wantsLayer = true
    blur.layer?.cornerRadius = radius
    blur.layer?.masksToBounds = true
    return blur
  }

  required init?(coder: NSCoder) { nil }
  override func accessibilityPerformPress() -> Bool {
    restore()
    return true
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func layout() {
    super.layout()
    // Clip the lower corners at the display edge without enlarging the hit area.
    material.frame = CGRect(
      x: 0, y: -Self.radius, width: bounds.width, height: bounds.height + Self.radius)
    handle.frame = bounds
    handle.needsDisplay = true
  }

  override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

  override func mouseDown(with event: NSEvent) {
    down = window?.convertPoint(toScreen: event.locationInWindow)
    (window as? OverlayPanel)?.settleSlide()
    dragged = false
  }
  override func mouseDragged(with event: NSEvent) {
    guard let down, let point = window?.convertPoint(toScreen: event.locationInWindow) else {
      return
    }
    if hypot(point.x - down.x, point.y - down.y) >= 3 { dragged = true }
    if point.y - down.y >= PreviewStack.restoreTravel {
      self.down = nil
      restore()
    }
  }
  override func mouseUp(with event: NSEvent) {
    defer { down = nil }
    if down != nil && !dragged { restore() }
  }
  override func scrollWheel(with event: NSEvent) {
    (window as? OverlayPanel)?.trackSwipe(event)
  }
}

extension AppController {
  func tuckPreviews(from source: OverlayPanel, origin: CGPoint) {
    let original = CGRect(origin: origin, size: source.frame.size)
    guard let screen = NSScreen.screens.first(where: { $0.frame.contains(origin) }) ?? source.screen
    else {
      source.setFrameOrigin(origin)
      return
    }
    let stack = previews.filter {
      !$0.pinned && !$0.queued && !$0.departing && ($0 === source || $0.screen == screen)
    }
    guard let first = stack.last, !stack.contains(where: { $0.tucked || $0.exporting }) else {
      source.setFrameOrigin(origin)
      return
    }
    hoveredPreview = nil
    for panel in stack {
      panel.finishFlight()
      panel.settleSlide()
      panel.expandedFrame = panel === source ? original : panel.frame
      if panel !== first { panel.orderOut(nil) }
    }
    first.expandedView = first.contentView
    let parked = previews.filter { !$0.pinned && !$0.departing && $0.stackScreen == screen }
    first.contentView = PreviewTab(thumbnail: first.frame.size, count: parked.count) {
      [weak self, weak first] in
      self?.restorePreviews(on: first?.screen ?? screen)
    }
    first.level = PreviewTab.windowLevel
    first.orderFrontRegardless()
    let tab = PreviewStack.tabFrame(
      for: first.expandedFrame ?? first.frame, display: screen.frame, visible: screen.visibleFrame)
    first.slide(to: tab.origin, opacity: 1, motion: .hide)
  }

  func restorePreviews(on screen: NSScreen? = nil) {
    for panel in previews where panel.hiddenByUser && (screen == nil || panel.stackScreen == screen) {
      panel.pause?.reason = .overflow
    }
    for panel in previews where panel.tucked && (screen == nil || panel.screen == screen) {
      guard let frame = panel.expandedFrame else { continue }
      panel.settleSlide()
      let visible = panel.screen?.visibleFrame ?? screen?.visibleFrame ?? frame
      panel.expandedFrame = nil
      if let view = panel.expandedView {
        panel.level = .floating
        panel.contentView = view
        panel.expandedView = nil
      }
      panel.alphaValue = 0
      panel.setFrame(
        CGRect(x: frame.minX, y: visible.minY, width: frame.width, height: frame.height),
        display: true)
      panel.orderFrontRegardless()
      panel.slide(to: frame.origin, opacity: 1)
    }
    arrangePreviews()
  }
}
