import Capture
import ScreenCaptureKit
import SwiftUI

@MainActor final class ScrollSession: ObservableObject {
  var onClose: (() -> Void)?
  var onCapture: ((Data) -> Void)?
  private(set) var metadata: ScrollMetadata?
  @Published var reviewOnFinish = false
  @Published private(set) var needsAccessibility = false
  private(set) var reviewRequested = false
  var showScrollingGuide: (@escaping () -> Void) -> Void = { done in done() }
  enum AccessPause { case guide, waitingForUser }
  @Published private(set) var accessPause: AccessPause?
  private var originalTarget: ScrollTarget?
  var makePicker = { AreaPicker() }
  var picker: AreaPicker?
  var panel: NSPanel?
  var border: NSWindow?
  var rect: CGRect = .zero
  var last: CGImage?
  var document = ScrollDocument()
  var reviewWindow: ScrollReviewWindow?
  var presentReview: ((NSWindow) -> Void)?
  var scale: CGFloat = 1
  @Published var finishing = false
  @Published var retaking: Int?
  @Published var replacing = false
  private var resumeStart = 0
  private var resumeSnap: Bool?
  var pendingReview: ScrollReviewModel?
  private var unmatched = false
  var filter: SCContentFilter?
  var config = SCStreamConfiguration()
  private enum ReadPhase { case idle, reading, closed }
  private var readPhase = ReadPhase.idle
  var closed: Bool { readPhase == .closed }
  var working: Bool { readPhase == .reading }
  private func finishRead() {
    if working { readPhase = .idle }
  }
  @Published private(set) var partial = false
  private var autoProgress = AutomaticScroll()
  private var target: ScrollTarget?
  private var awaitingFirstWheel = false
  var ensureScreenAccess: () -> Bool = { true }
  var screenStillAllowed: () -> Bool = { true }
  // Use the fresh permission probe at delivery, without launching a helper for every frame.
  var confirmAccess: () -> Bool = { true }
  var authorizeAuto: () -> Bool = { PermissionPane.accessibility.allowed }
  private var countdownTask: Task<Void, Never>?
  var targetAt: (CGPoint) -> ScrollTarget? = { ScrollTarget.at($0) }
  var postWheel: (ScrollTarget, CGPoint, Int32, Bool) -> Bool = {
    $0.send($1, delta: $2, sideways: $3)
  }
  private var clickedPoint: CGPoint?
  private var wheelPoint: CGPoint { clickedPoint ?? CGPoint(x: rect.midX, y: rect.midY) }
  var idle = 0
  var started = Date()
  var timer: Timer?
  @Published var message = L("Preparing capture…")
  @Published var sideways = false
  // Start conservatively for panes that amplify wheel deltas or ignore reverse steps.
  @Published var speed = 1
  var generation = 0
  var canChangeDirection: Bool {
    accessPause == nil && count <= 1 && !automatic && !finishing && !partial && !paused && !closed
  }
  func toggleDirection() {
    guard canChangeDirection else { return }
    generation += 1
    partial = false
    unmatched = false
    sideways.toggle()
    reviewOnFinish = false
    document = ScrollDocument()
    last = nil
    thumb = nil
    count = 0
    height = 0
    idle = 0
  }
  @Published var automatic = false
  @Published var paused = false
  @Published var count = 0
  @Published var height = 0
  @Published var thumb: NSImage?
  var request: ((@escaping (CGImage?) -> Void) -> Void)?
  func start(selection: CGRect? = nil, display: NSScreen? = nil) {
    if let selection, let display {
      use(selection, on: display)
      return
    }
    picker = makePicker()
    picker?.start(scrolling: true) { [weak self] box, screen in
      guard let self else { return }
      let anchor = self.picker?.autoScrollPoint
      self.picker = nil
      guard let box, let screen else {
        self.close()
        return
      }
      self.use(box, on: screen, anchor: anchor)
    }
  }
  private func use(_ box: CGRect, on screen: NSScreen, anchor: CGPoint? = nil) {
    guard SelectionTargets.canScroll(box) else {
      close()
      info(L("Select at least 60 × 100 points to scroll."))
      return
    }
    rect = box
    if let anchor, !armSuggestedScroll(at: anchor) { return }
    scale = screen.backingScaleFactor
    let delay = CaptureTimer().delay
    guard delay > 0 else { prepare(screen); return }
    countdownTask = Task { @MainActor in
      let source = PreviewTransition.screenRect(box, primaryTop: NSScreen.screens[0].frame.maxY)
      guard await CaptureCountdown.wait(delay, over: source) else { close(); return }
      if !closed { prepare(screen) }
    }
  }
  private var preparation: Task<Void, Never>?
  var loadScrollFilter = ScrollSource.filter

  func prepare(_ screen: NSScreen) {
    guard !closed, ensureScreenAccess() else { close(); return }
    guard
      let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value,
      let primary = NSScreen.screens.first
    else {
      close()
      NSApp.presentError(ScrollSourceError.unavailable)
      return
    }
    let origin = CGPoint(x: screen.frame.minX, y: primary.frame.maxY - screen.frame.maxY)
    let local = rect.offsetBy(dx: -origin.x, dy: -origin.y)
    openBar(screen)
    let controls = Set(
      [panel, border].compactMap { window in
        window.flatMap { CGWindowID(exactly: $0.windowNumber) }
      })
    preparation = Task { @MainActor in
      defer { preparation = nil }
      do {
        let ready = try await ScrollSource.resolve {
          guard !self.closed, self.screenStillAllowed() else { throw CancellationError() }
          return try await self.loadScrollFilter(id, controls)
        }
        guard !closed, screenStillAllowed() else { close(); return }
        filter = ready
        config.sourceRect = local
        config.width = Int(local.width * screen.backingScaleFactor)
        config.height = Int(local.height * screen.backingScaleFactor)
        config.showsCursor = false
        begin()
      } catch is CancellationError {
        close()
      } catch {
        guard !closed else { return }
        close()
        NSApp.presentError(error)
      }
    }
  }
  func openBar(_ screen: NSScreen) {
    let region = CGRect(
      x: rect.minX, y: NSScreen.screens[0].frame.maxY - rect.maxY, width: rect.width,
      height: rect.height)
    let outline = NSWindow(
      contentRect: region.insetBy(dx: -2, dy: -2), styleMask: .borderless, backing: .buffered,
      defer: false)
    outline.isOpaque = false
    outline.backgroundColor = .clear
    outline.isReleasedWhenClosed = false
    outline.ignoresMouseEvents = true
    outline.level = .floating
    outline.contentView?.wantsLayer = true
    outline.contentView?.layer?.borderColor = NSColor.systemBlue.cgColor
    outline.contentView?.layer?.borderWidth = 2
    border = outline
    outline.orderFrontRegardless()
    let v = NSHostingView(rootView: ScrollControls(session: self, compact: screen.visibleFrame.width < 720))
    let size = v.fittingSize
    let w = NSPanel(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    w.backgroundColor = .clear
    w.isOpaque = false
    w.hasShadow = true
    w.level = .statusBar
    w.hidesOnDeactivate = false
    w.isReleasedWhenClosed = false
    w.isMovableByWindowBackground = true
    w.contentView = v
    let r = screen.visibleFrame
    var x = min(max(region.midX - size.width / 2, r.minX + 5), r.maxX - size.width - 5)
    var y = region.minY - size.height - 10
    if y < r.minY { y = region.maxY + 10 }
    if y + size.height > r.maxY {
      y = r.maxY - size.height - 8
      x = region.maxX + size.width + 12 < r.maxX ? region.maxX + 10 : r.maxX - size.width - 8
    }
    let anchor = CGPoint(x: wheelPoint.x, y: NSScreen.screens[0].frame.maxY - wheelPoint.y)
    if CGRect(origin: CGPoint(x: x, y: y), size: size).contains(anchor) {
      y = anchor.y > r.midY ? r.minY + 8 : r.maxY - size.height - 8
    }
    w.setFrameOrigin(NSPoint(x: x, y: y))
    panel = w
    w.orderFrontRegardless()
  }
  func begin() {
    started = Date()
    timer = Timer.scheduledTimer(withTimeInterval: 0.22, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.tick() }
    }
    tick()
  }
  func tick() {
    guard accessPause == nil, !closed, !working, !paused, reviewWindow == nil else { return }
    guard screenStillAllowed() else { close(); return }
    if !finishing && Date().timeIntervalSince(started) > 180 {
      paused = true
      automatic = false
      message = L("Capture paused after 3 minutes.")
      return
    }
    readPhase = .reading
    let previous = last
    let scrollbarWidth = automatic ? Int(14 * scale) : 0
    let horizontal = sideways
    let version = generation
    let prior = document
    let lastJoin = automatic ? prior.lastJoin : nil
    let finalSample = finishing
    let handler: @Sendable (CGImage?) -> Void = { [weak self] raw in
      DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        let image = horizontal ? raw.flatMap { quarterTurn($0, clockwise: true) } : raw
        let alignment = previous.flatMap { a in
          image.flatMap { b in
            alignFrames(a, b, lastJoin: lastJoin)
              ?? AutomaticScroll.contentAlignment(
                a, b, scrollbarWidth: scrollbarWidth, sideways: horizontal, lastJoin: lastJoin)
          }
        }
        var next = prior
        let status = image.map { next.append($0, alignment: alignment) } ?? .failed
        DispatchQueue.main.async { [weak self, next] in
          guard let self, !self.closed else { return }
          guard self.screenStillAllowed() else { self.close(); return }
          self.finishRead()
          guard self.generation == version else { return }
          if self.automatic && self.targetAt(self.wheelPoint) != self.target {
            self.paused = true
            self.stopAuto(L("Window changed. Auto stopped."))
            return
          }
          self.accept(status, next, image: image, thumbnail: raw)
          if self.finishing {
            // If the user clicked during an in-flight capture, sample once more
            // after that frame. Never include a frame received after review opens.
            if finalSample || self.paused { self.completeCapture() } else { self.tick() }
          } else if self.automatic {
            self.continueAuto(status)
          }
        }
      }
    }
    sample(handler)
  }

  func sample(_ handler: @escaping @Sendable (CGImage?) -> Void) {
    if let request {
      request(handler)
      return
    }
    guard let filter else {
      handler(nil)
      return
    }
    SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, _ in
      handler(image)
    }
  }
  func accept(
    _ status: ScrollDocument.AppendResult, _ next: ScrollDocument, image: CGImage?,
    thumbnail: CGImage?
  ) {
    switch status {
    case .uncertain, .noMovement:
      idle += 1
      let wasUnmatched = unmatched
      unmatched = status == .uncertain
      if partial { return }
      if !automatic && unmatched && idle > 2 {
        message = L("Scroll back slightly to align the image.")
      } else if !automatic && !unmatched && wasUnmatched {
        message = manualInstruction
      }
      return
    case .limit, .failed:
      paused = true
      automatic = false
      unmatched = true
      message =
        status == .limit
        ? L("Limit reached. Finish the capture.") : L("Capture failed. Check permissions.")
      return
    case .added: break
    }
    partial = false
    unmatched = false
    document = next
    last = image
    count = next.count
    height = next.height
    idle = 0
    thumb = thumbnail.map { NSImage(cgImage: $0, size: .zero) }
    message =
      automatic
      ? L("Scrolling automatically…")
      : (sideways ? L("Scroll right inside the selection.") : L("Scroll down inside the selection."))
  }

  func finish(review: Bool = false) {
    beginFinish(review: review, sampledEnd: false)
  }

  private func beginFinish(review: Bool, sampledEnd: Bool) {
    guard accessPause == nil, !closed, !finishing, count > 0, reviewWindow == nil else { return }
    guard screenStillAllowed() else { close(); return }
    automatic = false
    finishing = true
    if review && !sideways { reviewOnFinish = true }
    reviewRequested = reviewOnFinish && !sideways
    guard !working else { return }
    if sampledEnd || partial || paused || (filter == nil && request == nil) {
      completeCapture()
    } else {
      tick()
    }
  }

  private func completeCapture() {
    if (paused || unmatched) && !partial {
      finishing = false
      partial = true
      message = L("Last frame missing. Use captured part?")
      return
    }
    if reviewRequested { showReview(); return }
    timer?.invalidate()
    timer = nil
    readPhase = .reading
    let snapshot = ScrollMetadata(document, scale: scale, rows: resumeStart..<document.height)
    let horizontal = sideways
    DispatchQueue.global(qos: .userInitiated).async {
      let png = snapshot.render().flatMap { image in
        horizontal ? quarterTurn(image, clockwise: false) : image
      }?.pngData()
      DispatchQueue.main.async { [weak self] in
        guard let self, !self.closed else { return }
        self.finishRead()
        guard self.screenStillAllowed(), self.confirmAccess() else { self.close(); return }
        guard let png else {
          self.finishing = false
          self.paused = true
          self.message = L("Could not stitch the images.")
          return
        }
        self.metadata = horizontal ? nil : snapshot
        self.close()
        self.onCapture?(png)
      }
    }
  }

  private func showReview() {
    guard !closed, count > 0, !sideways else { return }
    timer?.invalidate()
    timer = nil
    finishing = false
    panel?.orderOut(nil)
    border?.orderOut(nil)
    let model = ScrollReviewModel(
      document, scale: scale,
      snap: resumeSnap ?? UserDefaults.standard.bool(forKey: "scrollSnap"),
      warning: unmatched ? L("Last movement unmatched. Continue and scroll back slightly.") : nil)
    if resumeStart > 0 {
      model.select(.start, scrolling: false)
      model.cut(at: resumeStart)
      model.select(.end)
    }
    let size = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1000, height: 720)
    let window = ScrollReviewWindow(
      contentRect: CGRect(
        x: 0, y: 0, width: max(740, min(1080, size.width - 72)),
        height: max(575, min(800, size.height - 88))),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.title = L("Review scrolling capture")
    window.contentMinSize = CGSize(width: 740, height: 575)
    window.isReleasedWhenClosed = false
    window.acceptsMouseMovedEvents = true
    window.onDismiss = { [weak self] in self?.close() }
    model.discard = { [weak self] in self?.close() }
    model.finish = { [weak self, weak model] png in
      guard let self, let model, !self.closed else { return }
      guard self.screenStillAllowed(), self.confirmAccess() else { self.close(); return }
      self.metadata = model.metadata
      self.close()
      self.onCapture?(png)
    }
    model.retake = { [weak self, weak model] index in
      guard let self, let model else { return }
      self.beginRetake(index, in: model)
    }
    model.resume = { [weak self, weak model] document in
      guard let self, let model, !self.closed, self.ensureScreenAccess() else { return }
      self.resumeStart = model.cuts.start
      self.resumeSnap = model.snap
      self.dismissReview()
      self.document = document
      self.height = document.height
      self.generation += 1
      self.idle = 0
      self.paused = false
      self.partial = false
      self.border?.orderFrontRegardless()
      self.panel?.orderFrontRegardless()
      self.begin()
    }
    window.contentView = NSHostingView(rootView: ScrollReview(model: model))
    window.center()
    reviewWindow = window
    if let presentReview { presentReview(window) } else { window.makeKeyAndOrderFront(nil) }
  }

  private func dismissReview() {
    let window = reviewWindow
    reviewWindow = nil
    window?.onDismiss = nil
    if window?.isVisible == true || window?.isMiniaturized == true || retaking != nil {
      window?.close()
    }
    pendingReview = nil
    retaking = nil
  }

  func output() -> CGImage? {
    guard let image = document.render(rows: 0..<document.height) else { return nil }
    return sideways ? quarterTurn(image, clockwise: false) : image
  }

  func close() {
    guard !closed else { return }
    readPhase = .closed
    preparation?.cancel()
    preparation = nil
    countdownTask?.cancel()
    countdownTask = nil
    automatic = false
    target = nil
    dismissReview()
    timer?.invalidate()
    timer = nil
    panel?.close()
    border?.close()
    border = nil
    panel = nil
    onClose?()
  }
}

// MARK: - Automatic scrolling

extension ScrollSession {
  private var manualInstruction: String {
    sideways ? L("Scroll right inside the selection.") : L("Scroll down inside the selection.")
  }

  private func stopAuto(_ text: String) {
    automatic = false
    target = nil
    clickedPoint = nil
    awaitingFirstWheel = false
    message = text
  }

  private func continueAuto(_ status: ScrollDocument.AppendResult) {
    if awaitingFirstWheel {
      guard status != .uncertain else { stopAuto(L("Scroll back slightly to align the image.")); return }
      advance()
      return
    }
    switch autoProgress.sample(status) {
    case .advance: advance()
    case .backtrack: advance(backtracking: true)
    case .wait: break
    case .stalled: stopAuto(L("No movement. Scroll manually."))
    case .realign: stopAuto(L("Scroll back slightly to align the image."))
    case .finish:
      // This frame already confirmed the end while Auto still owned the target.
      beginFinish(review: false, sampledEnd: true)
    }
  }

  private func advance(backtracking: Bool = false) {
    guard automatic, !paused, !closed, !finishing, let target else { return }
    guard targetAt(wheelPoint) == target else {
      paused = true
      stopAuto(L("Window changed. Auto stopped."))
      return
    }
    awaitingFirstWheel = false
    let requested = AutomaticScroll.delta(in: rect, sideways: sideways, speed: speed)
    let delta = backtracking ? autoProgress.reverseStep : autoProgress.forwardStep(requested)
    guard authorizeAuto() else { stayManual(); return }
    if !postWheel(target, wheelPoint, delta, sideways) {
      if !authorizeAuto() {
        stayManual()
      } else if targetAt(wheelPoint) != target {
        paused = true
        stopAuto(L("Window changed. Auto stopped."))
      } else {
        stopAuto(L("No movement. Scroll manually."))
      }
    }
  }

  var statusText: String {
    if accessPause != nil { return L("Return to your page. Choose Auto or Resume to scroll manually.") }
    if needsAccessibility && message == manualInstruction {
      return L("Auto needs Accessibility. Scroll manually.")
    }
    return message
  }

  private func stayManual() {
    needsAccessibility = true
    stopAuto(manualInstruction)
  }

  // Lock the clicked window before the timer. Only a committed first frame may move it.
  func armSuggestedScroll(at point: CGPoint) -> Bool {
    // The included bottom edge in AppKit becomes the excluded maxY in Quartz.
    let point = CGPoint(x: point.x, y: point.y == rect.maxY ? rect.maxY - 0.5 : point.y)
    guard !closed, rect.contains(point), ensureScreenAccess() else { close(); return false }
    guard authorizeAuto() else {
      close()
      showScrollingGuide {}
      return false
    }
    // A window without a routable event target still supports manual capture.
    guard let window = targetAt(point) else { return true }
    clickedPoint = point
    startAuto(window)
    return true
  }

  private func requestAutoAccess() {
    stayManual()
    generation += 1  // Ignore a pending sample even if it arrives after the hub closes.
    panel?.orderOut(nil)
    border?.orderOut(nil)
    if accessPause == nil { originalTarget = targetAt(wheelPoint) }
    accessPause = .guide
    showScrollingGuide { [weak self] in
      guard let self, !self.closed, self.accessPause == .guide else { return }
      guard self.screenStillAllowed() else { self.close(); return }
      if self.originalTarget == nil {
        self.accessPause = nil
        self.paused = true
        self.partial = true
        self.message = L("Last frame missing. Use captured part?")
      } else {
        self.accessPause = .waitingForUser
      }
      self.border?.orderFrontRegardless()
      self.panel?.orderFrontRegardless()
    }
  }

  @discardableResult
  func resumeAfterGuide() -> Bool {
    guard !closed, accessPause == .waitingForUser else { return false }
    guard screenStillAllowed() else { close(); return false }
    guard let originalTarget, targetAt(wheelPoint) == originalTarget else { return false }
    self.originalTarget = nil
    accessPause = nil
    needsAccessibility = !authorizeAuto()
    started = Date()
    message = manualInstruction
    return true
  }

  func toggleAuto() {
    if automatic { stopAuto(manualInstruction); return }
    guard accessPause != .guide, count > 0, !paused, !closed, !finishing, reviewWindow == nil else { return }
    guard screenStillAllowed() else { close(); return }
    guard authorizeAuto() else { requestAutoAccess(); return }
    if accessPause != nil {
      guard let originalTarget, resumeAfterGuide() else { return }
      startAuto(originalTarget)
      return
    }
    needsAccessibility = false
    clickedPoint = nil
    guard let window = targetAt(wheelPoint) else { stopAuto(L("No movement. Scroll manually.")); return }
    startAuto(window)
  }

  private func startAuto(_ window: ScrollTarget) {
    target = window
    automatic = true
    autoProgress = AutomaticScroll()
    awaitingFirstWheel = true
    idle = 0
    message = count == 0 ? L("Preparing capture…") : L("Scrolling automatically…")
    if count > 0 && !working { advance() }
  }
}
