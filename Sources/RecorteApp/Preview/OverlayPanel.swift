import AppKit

final class OverlayPanel: NSPanel {
  // Keep identity separate from the pixels currently displayed by a privacy cover.
  let sourceImage: NSImage
  var shot: NSImage
  weak var privacyScan: PrivacyScan?
  var idleSeconds = 0.0
  var recordingURL: URL?
  var captureScale: CGFloat = 1
  var automaticSavePending = false
  var savedAutomatically = false
  var saveFailed = false
  var exporting = false
  var flight: PreviewFlight?
  var arrivalWaiters: [CheckedContinuation<Void, Never>] = []
  func waitForArrival() async {
    guard flight != nil else { return }
    await withCheckedContinuation { continuation in
      arrivalWaiters.append(continuation)
    }
  }

  enum Pause { case overflow, hidden }
  // An ordered-out window may lose its screen. Keep its stack on the original display.
  var pause: (reason: Pause, display: NSScreen)?
  var queued: Bool { pause != nil }
  var hiddenByUser: Bool { pause?.reason == .hidden }
  var stackScreen: NSScreen? {
    guard let display = pause?.display else { return screen }
    let key = NSDeviceDescriptionKey("NSScreenNumber")
    let number = display.deviceDescription[key] as? NSNumber
    return NSScreen.screens.first { ($0.deviceDescription[key] as? NSNumber) == number }
      ?? NSScreen.screens.first
  }

  var departing = false
  var expiryTimer: Timer?
  var slideTimer: Timer?
  var slideDestination: CGPoint?
  var swipeOrigin: CGPoint?
  var swipeDirection = PreviewGesture.pending
  var scrollGesture = PreviewScroll()
  let swipeMeter = CALayer()
  var expandedView: NSView?
  var expandedFrame: CGRect?
  var tucked: Bool { expandedFrame != nil }
  var onHide: ((CGPoint) -> Void)?
  var onTuck: ((CGPoint) -> Void)?
  var onDismiss: (() -> Void)?

  // Cursor rects alone do not reliably update over a non-key panel above a text editor.
  private var cursorTracking: NSTrackingArea?
  override var contentView: NSView? {
    willSet {
      if let cursorTracking { contentView?.removeTrackingArea(cursorTracking) }
      cursorTracking = nil
    }
    didSet {
      guard let contentView else { return }
      contentView.wantsLayer = true
      let area = NSTrackingArea(
        rect: .zero,
        options: [.activeAlways, .inVisibleRect, .cursorUpdate, .mouseMoved, .mouseEnteredAndExited],
        owner: self, userInfo: nil)
      contentView.addTrackingArea(area)
      cursorTracking = area
    }
  }

  func previewCursor(at location: CGPoint) -> NSCursor {
    if swipeOrigin != nil { return .closedHand }
    guard let contentView else { return .arrow }
    let point = contentView.superview?.convert(location, from: nil) ?? location
    let view = contentView.hitTest(point)
    if view is PreviewTab { return .pointingHand }
    if view is ScreenshotDrag.Handle || view is DragSurface.Handle { return .openHand }
    return .arrow
  }

  override func cursorUpdate(with event: NSEvent) {
    guard !exporting, !ignoresMouseEvents else { return }
    previewCursor(at: event.locationInWindow).set()
  }

  override func sendEvent(_ event: NSEvent) {
    if !pinned, !tucked, event.type == .scrollWheel, event.hasPreciseScrollingDeltas,
      !event.phase.isEmpty || !event.momentumPhase.isEmpty
    {
      trackSwipe(event)
      return
    }
    super.sendEvent(event)
    guard isVisible, !ignoresMouseEvents, !exporting else { return }
    switch event.type {
    case .cursorUpdate, .mouseMoved, .mouseEntered, .leftMouseDown, .leftMouseDragged, .leftMouseUp:
      let point = event.locationInWindow
      if swipeOrigin != nil || CGRect(origin: .zero, size: frame.size).contains(point) {
        previewCursor(at: point).set()
      }
    default: break
    }
  }
  var pinned = false {
    didSet { isMovable = pinned }
  }
  init(_ image: NSImage) {
    sourceImage = image
    shot = image
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    backgroundColor = .clear
    isOpaque = false
    hasShadow = true
    level = .floating
    hidesOnDeactivate = false
    acceptsMouseMovedEvents = true
    isMovableByWindowBackground = false
    isMovable = false
    isReleasedWhenClosed = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
  }
  func resizeImage(_ factor: CGFloat) {
    guard let screen else { return }
    let r = screen.visibleFrame
    let s = min(
      r.width / frame.width, r.height / frame.height,
      max(164 / frame.width, 90 / frame.height, factor))
    let w = frame.width * s
    let h = frame.height * s
    setFrame(
      CGRect(
        x: max(r.minX, min(frame.midX - w / 2, r.maxX - w)),
        y: max(r.minY, min(frame.midY - h / 2, r.maxY - h)), width: w, height: h), display: true)
  }
  override func scrollWheel(with event: NSEvent) {
    guard pinned else { return }
    if event.modifierFlags.contains(.option) {
      alphaValue = min(1, max(0.15, alphaValue + event.scrollingDeltaY * 0.01))
    } else {
      resizeImage(exp(min(0.3, max(-0.3, event.scrollingDeltaY * 0.01))))
    }
  }
}
