import SwiftUI

enum GuideKeys {
  static func action(
    key: UInt16, modifiers: NSEvent.ModifierFlags, inOwner: Bool,
    selecting: Bool, editing: Bool
  ) -> GuideAction? {
    guard inOwner, !editing, modifiers.intersection([.command, .control, .option]).isEmpty else { return nil }
    if selecting {
      // Tab is unused by the selector. Leave arrows, Return and Escape with the region.
      guard key == 48 else { return nil }
      return modifiers.contains(.shift) ? .back : .next
    }
    guard !modifiers.contains(.shift) else { return nil }
    switch key {
    case 53: return .skip
    case 123: return .back
    case 124: return .next
    default: return nil
    }
  }
}

private final class GuidePanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

@MainActor final class GuidedTour: NSObject {
  static let shared = GuidedTour()
  private let anchors = NSHashTable<GuideAnchor>.weakObjects()
  private var history = GuideHistory(defaults: .standard)
  private var generation = 0
  private var steps: [GuideStep] = []
  private var index = 0
  private var shade: NSPanel?
  private var bubble: NSPanel?
  private var monitor: Any?
  private var tracking: Timer?
  private var lastTarget = CGRect.null
  private var lastWindow = CGRect.null
  private(set) weak var owner: NSWindow?
  var current: GuideStep? { steps.indices.contains(index) ? steps[index] : nil }
  var enabled = true

  private override init() {
    super.init()
    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(activated), name: NSWindow.didBecomeKeyNotification, object: nil)
    for name in [
      NSWindow.willCloseNotification, NSWindow.willMiniaturizeNotification,
      NSWindow.didResignKeyNotification,
    ] {
      center.addObserver(self, selector: #selector(leaving), name: name, object: nil)
    }
  }

  @objc private func activated(_ note: Notification) {
    guard let window = note.object as? NSWindow else { return }
    if owner != nil && owner !== window { dismiss() }
    schedule(window)
  }

  @objc private func leaving(_ note: Notification) {
    if let window = note.object as? NSWindow, owner === window { dismiss() }
  }

  func register(_ anchor: GuideAnchor) {
    anchors.add(anchor)
    if let window = anchor.window, history.shouldShow(anchor.step.feature) { schedule(window) }
  }

  private func schedule(_ window: NSWindow) {
    guard enabled, owner == nil else { return }
    let version = generation
    let delay = window is OverlayPanel ? 0.55 : 0.25
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak window] in
      guard let window, version == self.generation else { return }
      self.present(in: window)
    }
  }

  func replay() {
    dismiss()
    history.reset()
    if let window = NSApp.keyWindow { schedule(window) }
  }

  private func anchor(_ step: GuideStep, in window: NSWindow) -> GuideAnchor? {
    anchors.allObjects.first { $0.window === window && $0.step == step && $0.target != nil }
  }

  private func eligible(_ window: NSWindow, _ feature: GuideFeature) -> Bool {
    guard window.isVisible, !window.isMiniaturized, window.alphaValue > 0,
      NSApp.modalWindow == nil, !window.ignoresMouseEvents
    else { return false }
    if let app = NSApp.delegate as? AppController {
      guard !app.busy, !app.screenPermission.isRequesting, app.recorder == nil else { return false }
      if app.picker != nil && !(window is RegionWindow) { return false }
      if app.scroll != nil && feature != .scroll && !(window is RegionWindow) { return false }
    }
    if let preview = window as? OverlayPanel {
      return feature == .preview && preview.flight == nil && !preview.tucked && !preview.queued
        && !preview.departing && !preview.pinned && !(NSApp.keyWindow is RegionWindow)
    }
    if let region = window.contentView as? RegionView, region.dragging || region.cropping {
      return false
    }
    return window.isKeyWindow || feature == .scroll
  }

  func present(in window: NSWindow) {
    guard enabled, owner == nil, NSEvent.pressedMouseButtons == 0 else { return }
    for feature in GuideFeature.allCases where history.shouldShow(feature) && eligible(window, feature) {
      let visible = feature.steps.filter { anchor($0, in: window) != nil }
      guard !visible.isEmpty else { continue }
      steps = visible
      owner = window
      guard render() else { dismiss(); return }
      history.markShown(feature)
      if feature == .ruler { window.contentView?.needsDisplay = true }
      monitor = NSEvent.addLocalMonitorForEvents(
        matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .scrollWheel, .magnify]
      ) { [weak self] event in
        guard let self, event.window !== self.bubble else { return event }
        if event.type == .keyDown, let owner = self.owner,
          let action = GuideKeys.action(
            key: event.keyCode, modifiers: event.modifierFlags, inOwner: event.window === owner,
            selecting: owner is RegionWindow, editing: owner.firstResponder is NSTextView)
        {
          self.act(action)
          return nil
        }
        // Preserve the original event, especially the start of a drag on the capture canvas.
        self.dismiss()
        return event
      }
      tracking = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self, !self.render() else { return }
          self.dismiss()
        }
      }
      return
    }
  }

  func act(_ action: GuideAction) {
    guard current != nil else { return }
    switch action {
    case .disable: history.disable(); dismiss(); return
    case .skip: dismiss(); return
    case .back: index = max(0, index - 1)
    case .next: index += 1
    }
    lastTarget = .null
    if !render() { dismiss() }
  }

  private func panel(in window: NSWindow, decorative: Bool) -> NSPanel {
    let panel = GuidePanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = !decorative
    panel.ignoresMouseEvents = decorative
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.animationBehavior = .none
    panel.sharingType = .none
    panel.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle, .stationary]
    panel.level = window.level
    window.addChildWindow(panel, ordered: .above)
    return panel
  }

  private func render() -> Bool {
    guard let owner, let step = current, eligible(owner, step.feature),
      let target = anchor(step, in: owner)?.target,
      let screen = NSScreen.screens.first(where: {
        $0.frame.contains(CGPoint(x: target.midX, y: target.midY))
      })
    else { return false }
    let frame = owner.frame
    let inside = frame.intersection(screen.visibleFrame)
    guard
      let placement = TipPlacement(target: target, visible: inside)
        ?? TipPlacement(target: target, visible: screen.visibleFrame)
    else { return false }
    if lastTarget == target && lastWindow == frame { return true }
    lastTarget = target
    lastWindow = frame
    let padding: CGFloat = step == .thumbnail ? 4 : -4
    let hole = CGRect(
      x: target.minX - frame.minX, y: frame.maxY - target.maxY,
      width: target.width, height: target.height
    ).insetBy(dx: padding, dy: padding)
    let shade = shade ?? panel(in: owner, decorative: true)
    self.shade = shade
    shade.contentView = NSHostingView(rootView: Spotlight(hole: hole))
    shade.setFrame(frame, display: true)
    shade.orderFrontRegardless()
    let bubble = bubble ?? panel(in: owner, decorative: false)
    self.bubble = bubble
    let card = TipCard(step: step, index: index, count: steps.count, placement: placement) { [weak self] in
      self?.act($0)
    }
    bubble.contentView = NSHostingView(rootView: card)
    bubble.setFrame(placement.frame, display: true)
    bubble.orderFrontRegardless()
    NSAccessibility.post(
      element: bubble, notification: .announcementRequested,
      userInfo: [
        .announcement: "\(step.title). \(step.message)",
        .priority: NSAccessibilityPriorityLevel.medium.rawValue,
      ])
    return true
  }

  func dismiss() {
    generation += 1
    tracking?.invalidate()
    tracking = nil
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    if current == .measure { owner?.contentView?.needsDisplay = true }
    owner = nil
    for panel in [bubble, shade].compactMap({ $0 }) {
      panel.parent?.removeChildWindow(panel)
      panel.orderOut(nil)
      panel.contentView = nil
    }
    shade = nil
    bubble = nil
    steps = []
    index = 0
    lastTarget = .null
  }
}
