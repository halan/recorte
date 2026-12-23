import Capture
import SwiftUI

class RegionView: NSView {
  var start = CGPoint.zero, box = CGRect.zero
  private var pendingStart: CGPoint?
  let smart = SmartSelection()
  var smartEnabled = false
  var startScroll: ((CGRect) -> Void)?
  private var clickTarget: CGRect?
  func scrollAnchor(in target: CGRect) -> CGPoint {
    if let rawPointer, target.contains(rawPointer) { return rawPointer }
    return CGPoint(x: target.midX, y: target.midY)
  }

  func acceptSuggestion(_ target: CGRect) {
    if scrolling, let startScroll { startScroll(target) } else { finish?(target) }
  }

  var showScrollLimit = false
  var snapshot: CGImage? {
    didSet {
      smart.clear(reset: true)
      map = nil
      if dragging, snapshot != nil, let pendingStart {
        // The first frozen frame can arrive after mouse-down. Re-align the
        // original point now that the actual pixel density is known.
        start = onGrid(pendingStart)
        self.pendingStart = nil
      }
      if dragging, snapActive, let rawPointer {
        drag(to: rawPointer)
      } else if !dragging, let point = rawPointer ?? pointer {
        hover(at: point)
      }
    }
  }
  func frozenOutput(in rect: CGRect) -> CGImage? {
    guard let snapshot, let cropped = frozenSelection(snapshot, box: rect, display: bounds.size)
    else { return nil }
    guard ruler else { return cropped }
    return rendering(board, in: rect).composite(over: cropped)
  }

  var ruler = false { didSet { if ruler != oldValue { map = nil } } }
  var grid = CompositionGrid.off { didSet { needsDisplay = true } }
  var board = RulerBoard()
  var confirmRulerAccess: () -> Bool = { false }
  var captureObjects: (([RulerCrop]) -> Void)?
  var objectPadding: CGFloat = 0
  private var loop = RulerLoop()
  private var missedLoop = false
  private let contraction = RulerContraction()
  var snapToGuides: Bool {
    get { UserDefaults.standard.object(forKey: "rulerGuideSnap") as? Bool ?? true }
    set { UserDefaults.standard.set(newValue, forKey: "rulerGuideSnap") }
  }
  var snapToAreas: Bool {
    get { UserDefaults.standard.object(forKey: "rulerAreaSnap") as? Bool ?? true }
    set { UserDefaults.standard.set(newValue, forKey: "rulerAreaSnap") }
  }
  var alternateInk = false
  func rulerInk(at point: CGPoint) -> NSColor {
    let primary = RulerPreferences.ink("rulerPrimary", fallback: RulerPreferences.primary)
    let alternate = RulerPreferences.ink("rulerAlternate", fallback: RulerPreferences.alternate)
    guard UserDefaults.standard.bool(forKey: "rulerContrast"),
      let (r, g, b) = edges?.sample(at: point)
    else { return alternateInk ? alternate : primary }
    return RulerPreferences.contrast(
      primary, alternate, on: NSColor(srgbRed: r, green: g, blue: b, alpha: 1))
  }
  func rendering(_ board: RulerBoard, in area: CGRect) -> RulerRendering {
    RulerRendering(board: board, scale: scale, bounds: area, ink: { [self] in rulerInk(at: $0) })
  }
  var sendRulerBehind: (() -> Void)?
  private(set) var rulerInBackground = false

  func setBackgroundMode(_ active: Bool) {
    rulerInBackground = active
    window?.ignoresMouseEvents = active
    if active {
      contraction.stop()
      window?.resignKey()
      snapshot = nil
      pointer = nil
      rawPointer = nil
      measurement = nil
      hoverPlacement = RulerHoverPlacement()
    } else {
      modifiers = []
      suspended = false
    }
    needsDisplay = true
  }

  var hoverPlacement = RulerHoverPlacement()
  private(set) var showRulerHints = false
  private var hintTimer: Timer?
  func revealRulerHints() {
    showRulerHints = true
    hintTimer?.invalidate()
    hintTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.showRulerHints = false
        self?.needsDisplay = true
      }
    }
    needsDisplay = true
  }
  var cropping = false { didSet { if cropping != oldValue { map = nil } } }
  var spaceHeld = false
  var crosshair = false
  var showingCrosshair: Bool { crosshair || modifiers.contains(.shift) }
  var tolerance: RulerTolerance {
    get {
      RulerTolerance(rawValue: UserDefaults.standard.object(forKey: "rulerTolerance") as? Int ?? 13)
        ?? .medium
    }
    set {
      UserDefaults.standard.set(newValue.rawValue, forKey: "rulerTolerance")
      map = nil
      revealRulerHints()
      if let point = rawPointer { hover(at: point) }
    }
  }
  private var rightPress: NSEvent?
  private var movingGuide: RulerMark?
  var displayedBoard: RulerBoard {
    guard let movingGuide, case .guide(let horizontal, _) = movingGuide, let pointer else {
      return board
    }
    var preview = board
    preview.move(movingGuide, to: horizontal ? pointer.y : pointer.x)
    return preview
  }
  func guidePoint(_ point: CGPoint) -> CGPoint {
    let aligned = onGrid(point)
    return snapActive ? edges?.snap(aligned) ?? aligned : aligned
  }
  static let letterBoundsKey = "rulerLetterBounds"
  var useLetterBounds: Bool {
    get { UserDefaults.standard.object(forKey: Self.letterBoundsKey) as? Bool ?? true }
    set {
      UserDefaults.standard.set(newValue, forKey: Self.letterBoundsKey)
      if let point = rawPointer ?? pointer { hover(at: point) }
      needsDisplay = true
    }
  }
  private var map: EdgeMap?
  private var edges: EdgeMap? {
    // Each display has its own frozen map but shares the same preference.
    let letterBounds = !ruler || cropping || useLetterBounds
    let level = ruler && !cropping ? tolerance : nil
    let threshold = level.map { RulerPreferences.threshold($0) }
    if map?.useLetterBounds != letterBounds || map?.rulerTolerance != threshold, let snapshot {
      map = EdgeMap(
        snapshot, width: bounds.width, rulerTolerance: level,
        useLetterBounds: letterBounds, threshold: threshold)
    }
    return map
  }
  private var equalMargins = false
  private var pressedSnap = false
  private var pressedTimer = false
  var timerPosition: CGPoint { CGPoint(x: 100, y: bounds.maxY - 36) }
  var showsTimer: Bool {
    !ruler && switchMode == nil && !reviewing && !dragging && (box.isEmpty || choosingWindow)
  }
  func hitsTimer(_ p: CGPoint) -> Bool {
    showsTimer && abs(p.x - timerPosition.x) < 60 && abs(p.y - timerPosition.y) < 15
  }
  private func toggleTimer() {
    if recordAction != nil && reviewing {
      recordingTiming.toggle()
      return
    }
    CaptureTimer.toggle()
    if recordAction != nil { recordingTiming.countdown = RecordingTiming().countdown }
    for window in NSApp.windows where window.contentView is RegionView {
      window.contentView?.needsDisplay = true
    }
    needsDisplay = true
  }
  private var rawPointer: CGPoint?
  private(set) var dragging = false
  private(set) var suspended = false
  private(set) var proposal: SelectionPreview?
  var measurement: GapMeasurement?
  var snapActive: Bool { snapping && !suspended && fixed == nil }
  private var modifiers: NSEvent.ModifierFlags = []

  var snapPosition: CGPoint { CGPoint(x: bounds.maxX - 100, y: bounds.maxY - 36) }
  func hitsSnap(_ p: CGPoint) -> Bool {
    fixed == nil && (ruler || snapping || (box.isEmpty && !reviewing))
      && abs(p.x - snapPosition.x) < 58 && abs(p.y - snapPosition.y) < 15
  }
  private func toggleSnap() {
    UserDefaults.standard.set(!snapping, forKey: snapKey)
    for w in NSApp.windows {
      guard let view = w.contentView as? RegionView else { continue }
      view.proposal = nil
      if view.dragging, let point = view.rawPointer {
        view.drag(to: point)
      } else if let point = view.rawPointer ?? view.pointer {
        view.hover(at: point)
      }
      view.needsDisplay = true
    }
  }

  private var snapKey: String { ruler ? "rulerSnap" : (scrolling ? "scrollSnap" : "captureSnap") }
  var snapping: Bool { UserDefaults.standard.bool(forKey: snapKey) }

  private func readModifiers(_ event: NSEvent) {
    modifiers = event.modifierFlags
    suspended = modifiers.contains(.option) || rightPress != nil
  }

  override func flagsChanged(with event: NSEvent) {
    readModifiers(event)
    guard let point = rawPointer ?? pointer else { return }
    if dragging { drag(to: point) } else { hover(at: point) }
    needsDisplay = true
  }

  func hover(at point: CGPoint) {
    rawPointer = point
    showScrollLimit = false
    measurement = nil
    pointer = point
    guard snapActive, !reviewing, !hitsSnap(point), !hitsTimer(point),
      !subviews.contains(where: { !($0 is RulerContraction) && !$0.isHidden && $0.frame.contains(point) }),
      let edges
    else {
      smart.clear(reset: !snapping)
      return
    }
    if smartEnabled && !dragging { smart.hover(point, view: self, edges: edges) }
    if ruler {
      if !cropping {
        measurement = edges.rulerReading(
          at: point, board: board, snapToGuides: snapToGuides, snapToAreas: snapToAreas)
      }
    } else {
      pointer = edges.snap(point)
    }
  }

  private func onGrid(_ point: CGPoint) -> CGPoint {
    let density = snapping && fixed == nil ? scale : 1
    return CGPoint(
      x: min(bounds.width, max(0, (point.x * density).rounded() / density)),
      y: min(bounds.height, max(0, (point.y * density).rounded() / density)))
  }
  var freeze = false
  var ratio: CGFloat?
  var sizeLocked = false
  var pointer: CGPoint?
  var tracking: NSTrackingArea?
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let tracking { removeTrackingArea(tracking) }
    let area = NSTrackingArea(
      rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited],
      owner: self)
    addTrackingArea(area)
    tracking = area
  }
  override func mouseExited(with event: NSEvent) {
    if choosingWindow {
      selectedRecordingWindow = nil
      box = .zero
    }
    hoverPlacement = RulerHoverPlacement()
    smart.clear()
    rawPointer = nil
    pointer = nil
    measurement = nil
    needsDisplay = true
  }
  override func mouseMoved(with e: NSEvent) {
    guard !rulerInBackground else { return }
    if smartEnabled || ruler || recordAction != nil || choosingWindow,
      let window, !window.isKeyWindow, !dragging
    {
      window.makeKey()
      window.makeFirstResponder(self)
    }
    if choosingWindow {
      highlightWindow(at: convert(e.locationInWindow, from: nil))
      return
    }
    readModifiers(e)
    hover(at: convert(e.locationInWindow, from: nil))
    if fixed != nil { mouseDragged(with: e) }
    if let p = pointer {
      if hitsSnap(p) {
        NSCursor.pointingHand.set()
      } else if subviews.contains(where: { !($0 is RulerContraction) && !$0.isHidden && $0.frame.contains(p) }
      ) {
        NSCursor.arrow.set()
      } else if reviewing, let grip = grip(at: p) {
        switch grip {
        case .left, .right: NSCursor.resizeLeftRight.set()
        case .top, .bottom: NSCursor.resizeUpDown.set()
        default: NSCursor.crosshair.set()
        }
      } else if reviewing && box.contains(p) {
        NSCursor.openHand.set()
      } else {
        NSCursor.crosshair.set()
      }
    }
    needsDisplay = true
  }
  var fixed: CGSize?
  var scrolling = false
  var finish: ((CGRect?) -> Void)?
  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
  var switchMode: ((AppCommand) -> Void)?
  var remember: ((CGRect) -> Void)?
  var beginSelection: (() -> Void)?
  weak var strip: NSView?
  @Observable final class CameraChoice { var enabled = false }
  let cameraChoice = CameraChoice()
  var recordingTiming = RecordingTiming()
  var inputChanged: (() -> Void)?
  func setCamera(_ enabled: Bool) {
    guard enabled != cameraChoice.enabled else { return }
    cameraChoice.enabled = enabled
    inputChanged?()
  }
  var recordingInsertion = false
  var recordAction: ((RecordingMode) -> Void)?
  var recordableWindows: [(CGWindowID, CGRect)] = []
  var selectedRecordingWindow: CGWindowID?
  var choosingWindow = false
  private var bar: NSView?
  private var original = CGRect.zero
  private var activeGrip: SelectionGrip?
  private var moving = false
  var reviewing: Bool { bar != nil }

  func highlightWindow(at point: CGPoint) {
    let item = bounds.contains(point) ? recordableWindows.first { $0.1.contains(point) } : nil
    selectedRecordingWindow = item?.0
    if item != nil { setCamera(false) }
    box = item?.1 ?? .zero
    pointer = nil
    needsDisplay = true
  }
  func resetSelection(keepCamera: Bool = false) {
    contraction.stop()
    if !keepCamera { setCamera(false) }
    smart.clear()
    selectedRecordingWindow = nil
    choosingWindow = false
    showRulerHints = false
    bar?.removeFromSuperview()
    bar = nil
    box = .zero
    proposal = nil
    measurement = nil
    dragging = false
    sizeLocked = false
    strip?.isHidden = false
    window?.makeFirstResponder(self)
    needsDisplay = true
  }

  private func grip(at p: CGPoint) -> SelectionGrip? {
    guard !sizeLocked else { return nil }
    return SelectionGrip.allCases.min {
      let a = $0.point(in: box)
      let b = $1.point(in: box)
      return hypot(a.x - p.x, a.y - p.y) < hypot(b.x - p.x, b.y - p.y)
    }.flatMap { g in
      let a = g.point(in: box)
      return max(abs(a.x - p.x), abs(a.y - p.y)) <= 14 ? g : nil
    }
  }

  func review() {
    remember?(box)
    bar?.removeFromSuperview()
    strip?.isHidden = true
    if recordAction != nil {
      let controls = RecordingOptions(
        width: pointValue(box.width), height: pointValue(box.height), limit: bounds.size,
        insertion: recordingInsertion, availableWidth: bounds.width,
        camera: Binding(
          get: { [weak self] in self?.cameraChoice.enabled ?? false },
          set: { [weak self] in self?.setCamera($0) }),
        microphoneChanged: { [weak self] on in if on { self?.inputChanged?() } },
        timing: recordingTiming,
        isolated: selectedRecordingWindow != nil, fullDisplay: box == bounds
      ) { [weak self] size, mode in
        guard let self else { return }
        if size == .zero {
          self.finish?(nil)
          return
        }
        if size != self.box.size {
          let wasWindow = self.selectedRecordingWindow != nil
          self.selectedRecordingWindow = nil
          self.box = placeSelection(
            CGRect(
              x: self.box.minX, y: self.box.maxY - size.height, width: size.width,
              height: size.height), in: self.bounds, scale: self.scale)
          // Resizing replaces window isolation with a screen region. Review its contents first.
          if wasWindow {
            self.review()
            return
          }
        }
        if let mode { self.recordAction?(mode) } else { self.review() }
      }
      let host = NSHostingView(rootView: controls)
      let size = host.fittingSize
      host.frame = captureBarFrame(
        for: box, size: CGSize(width: size.width - 16, height: size.height - 16),
        in: bounds.insetBy(dx: 8, dy: 8), gap: 40
      ).insetBy(dx: -8, dy: -8)
      bar = host
      addSubview(host)
      window?.makeFirstResponder(self)
      needsDisplay = true
      return
    }
    let controls = SelectionBar(
      width: pointValue(box.width), height: pointValue(box.height), initial: box.size, scale: scale,
      limit: bounds.size, ratio: ratio, locked: sizeLocked,
      stacked: CaptureToolbarLayout.stacks(in: bounds.width),
      apply: { [weak self] size, ratio, locked, mode in
        guard let self else { return }
        self.box = placeSelection(
          CGRect(
            x: self.box.minX, y: self.box.maxY - size.height,
            width: size.width, height: size.height), in: self.bounds, scale: self.scale)
        self.sizeLocked = locked
        self.ratio = ratio
        if let mode {
          self.remember?(self.box)
          self.switchMode?(mode)
        } else {
          self.review()
        }
      })
    let host = NSHostingView(rootView: controls)
    let margin: CGFloat = 6
    let size = CGSize(
      width: host.fittingSize.width - margin * 2, height: host.fittingSize.height - margin * 2)
    host.frame = captureBarFrame(for: box, size: size, in: bounds.insetBy(dx: margin, dy: margin))
      .insetBy(dx: -margin, dy: -margin)
    bar = host
    addSubview(host)
    window?.makeFirstResponder(self)
    needsDisplay = true
  }

  func cancelRulerGesture() {
    rightPress = nil
    movingGuide = nil
    spaceHeld = false
    cropping = false
    resetSelection()
  }

  var currentReading: String? {
    let size: CGSize
    if let measurement {
      size = measurement.size(at: scale)
    } else if dragging && (box.width > 0 || box.height > 0) {
      size = box.size
    } else if let last = board.marks.last {
      switch last {
      case .object(let rect), .distance(let rect): size = rect.size
      case .guide: return nil
      }
    } else {
      return nil
    }
    return RulerFormat.current.clipboard(size, scale: scale)
  }

  override func keyUp(with event: NSEvent) {
    if ruler, event.keyCode == 49 { spaceHeld = false } else { super.keyUp(with: event) }
  }

  override func keyDown(with e: NSEvent) {
    if !ruler, e.charactersIgnoringModifiers?.lowercased() == "t",
      e.modifierFlags.intersection([.command, .control, .option]).isEmpty
    {
      if !e.isARepeat { toggleTimer() }
      return
    }
    if handleRecordingKey(e) { return }
    if dragging, proposal?.group?.suggestedMargin != nil, let rawPointer,
      e.charactersIgnoringModifiers?.lowercased() == "e",
      e.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
    {
      if !e.isARepeat {
        equalMargins.toggle()
        drag(to: rawPointer)
      }
      return
    }
    if choosingWindow, recordAction == nil, [36, 76].contains(e.keyCode) {
      if !e.isARepeat, selectedRecordingWindow != nil, !box.isEmpty { finish?(box) }
      return
    }
    if handleTargetKey(e) { return }
    if ruler && handleRulerKey(e) { return }
    if e.charactersIgnoringModifiers?.lowercased() == "g", !e.isARepeat,
      e.modifierFlags.intersection([.command, .control, .option]).isEmpty
    {
      toggleSnap()
      return
    }
    if ruler && e.modifierFlags.contains(.command) && e.charactersIgnoringModifiers == "c" {
      if let value = currentReading {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        return
      }
      guard box.width > 0 || box.height > 0 else { return }
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(
        dimensions + "   ← " + px(box.minX) + "   ↑ " + px(bounds.maxY - box.maxY)
          + "   → " + px(bounds.maxX - box.maxX) + "   ↓ " + px(box.minY), forType: .string)
      return
    }
    if e.keyCode == 53 {
      finish?(nil)
      return
    }
    if reviewing {
      if e.keyCode == 36 || e.keyCode == 76 {
        finish?(box)
        return
      }
      if (123...126).contains(e.keyCode) {
        let step: CGFloat = e.modifierFlags.contains(.shift) ? 10 : 1
        let dx: CGFloat = e.keyCode == 123 ? -step : (e.keyCode == 124 ? step : 0)
        let dy: CGFloat = e.keyCode == 125 ? -step : (e.keyCode == 126 ? step : 0)
        selectedRecordingWindow = nil
        box = placeSelection(box.offsetBy(dx: dx, dy: dy), in: bounds, scale: scale)
        review()
        return
      }
    }
    if let key = e.charactersIgnoringModifiers?.lowercased(),
      let id = AppCommand.selectionCommands[key]
    {
      if id != .timer { switchMode?(id) }
    }
  }
  override func rightMouseDown(with event: NSEvent) {
    guard ruler else {
      super.rightMouseDown(with: event)
      return
    }
    rightPress = event
  }
  override func rightMouseDragged(with event: NSEvent) {
    guard let rightPress else { return }
    if !dragging { mouseDown(with: rightPress) }
    mouseDragged(with: event)
  }
  override func rightMouseUp(with event: NSEvent) {
    guard rightPress != nil else { return }
    if dragging {
      mouseUp(with: event)
      rightPress = nil
      readModifiers(event)
    } else {
      rightPress = nil
      readModifiers(event)
      hover(at: convert(event.locationInWindow, from: nil))
      if !cropping { showRulerMenu(event) }
    }
    needsDisplay = true
  }

  override func mouseDown(with e: NSEvent) {
    showRulerHints = false
    contraction.stop()
    pressedTimer = hitsTimer(convert(e.locationInWindow, from: nil))
    if pressedTimer { return }
    pressedSnap = !choosingWindow && hitsSnap(convert(e.locationInWindow, from: nil))
    if pressedSnap { return }
    beginSelection?()
    if choosingWindow {
      highlightWindow(at: convert(e.locationInWindow, from: nil))
      if !box.isEmpty {
        if recordAction == nil {
          // Keep the matching mouse-up out of the area drag handler.
          finish?(box)
        } else {
          choosingWindow = false
          review()
        }
      } else {
        NSSound.beep()
      }
      return
    }
    window?.makeFirstResponder(self)
    let point = convert(e.locationInWindow, from: nil)
    readModifiers(e)
    clickTarget = highlighted.flatMap { $0.contains(point) ? $0 : nil }
    smart.clear()
    rawPointer = point
    dragging = true
    equalMargins = false
    measurement = nil
    proposal = nil
    pendingStart = snapshot == nil && snapping ? point : nil
    start = onGrid(point)
    loop = RulerLoop()
    missedLoop = false
    if ruler && !cropping && !suspended {
      loop.append(start)
      movingGuide = board.nearestGuide(at: point)
    }
    original = box
    activeGrip = reviewing ? grip(at: start) : nil
    moving = reviewing && activeGrip == nil && (sizeLocked || box.contains(start))
    if moving && !box.contains(start) {
      original = placeSelection(
        CGRect(
          x: start.x - box.width / 2, y: start.y - box.height / 2,
          width: box.width, height: box.height), in: bounds)
    }
    if moving && e.clickCount == 2, recordAction != nil {
      dragging = false
      return
    }
    selectedRecordingWindow = nil
    if moving && e.clickCount == 2 {
      finish?(box)
      return
    }
    if !moving && activeGrip == nil {
      box = .zero
    }
    bar?.removeFromSuperview()
    bar = nil
    strip?.isHidden = true
    needsDisplay = true
  }
  override func mouseDragged(with e: NSEvent) {
    if pressedTimer || choosingWindow { return }
    if (ruler || recordAction != nil) && !dragging { return }
    if pressedSnap { return }
    readModifiers(e)
    drag(to: convert(e.locationInWindow, from: nil))
  }

  private func drag(to point: CGPoint) {
    if hypot(start.x - point.x, start.y - point.y) > 3 || suspended { clickTarget = nil }
    let last = rawPointer ?? point
    rawPointer = point
    if movingGuide != nil {
      pointer = guidePoint(point)
      needsDisplay = true
      return
    }
    if ruler, spaceHeld, dragging, !box.isEmpty {
      loop = RulerLoop()
      let moved = placeSelection(
        box.offsetBy(dx: point.x - last.x, dy: point.y - last.y), in: bounds, scale: scale)
      start.x += moved.minX - box.minX
      start.y += moved.minY - box.minY
      box = moved
      pointer = point
      proposal = nil
      needsDisplay = true
      return
    }
    let p = onGrid(point)
    pointer = p
    missedLoop = false
    if ruler, !cropping, snapActive, !modifiers.contains(.shift), !spaceHeld {
      loop.append(p)
      if let area = loop.enclosure(endingAt: p) {
        let end = CGPoint(x: area.maxX, y: area.maxY)
        if let fit = edges?.enclosedObject(from: area.origin, to: end), loop.surrounds(fit.box) {
          box = fit.box
          proposal = fit
        } else {
          missedLoop = true
          box = .zero
          proposal = nil
        }
        needsDisplay = true
        return
      }
    }
    let result = SelectionDrag(
      point: p, start: start, original: original, current: box, bounds: bounds,
      scale: scale, activeGrip: activeGrip, moving: moving, ratio: ratio, fixed: fixed,
      ruler: ruler, cropping: cropping, scrolling: scrolling, shift: modifiers.contains(.shift),
      edges: snapActive ? edges : nil, prior: proposal, equalMargins: equalMargins)
    box = result.box
    proposal = result.proposal
    needsDisplay = true
  }

  override func mouseUp(with e: NSEvent) {
    if pressedTimer {
      pressedTimer = false
      if hitsTimer(convert(e.locationInWindow, from: nil)) { toggleTimer() }
      return
    }
    if choosingWindow { return }
    if pressedSnap {
      pressedSnap = false
      if hitsSnap(convert(e.locationInWindow, from: nil)) { toggleSnap() }
      return
    }
    if (ruler || recordAction != nil) && !dragging { return }
    mouseDragged(with: e)
    dragging = false
    spaceHeld = false
    defer { clickTarget = nil }
    if let clickTarget, snapActive {
      acceptSuggestion(clickTarget)
      return
    }
    let enclosingBox = proposal?.raw
    proposal = nil
    if ruler {
      finishRulerGesture(e, enclosingBox: enclosingBox)
      return
    }
    let valid = box.width > 2 && box.height > 2
    if switchMode != nil || recordAction != nil {
      if valid { review() } else { resetSelection() }
    } else {
      finish?(valid ? box : nil)
    }
  }

  private func finishRulerGesture(_ e: NSEvent, enclosingBox: CGRect?) {
    if movingGuide != nil {
      board = displayedBoard
      movingGuide = nil
      return
    }
    if cropping {
      if box.width > 2 && box.height > 2 { finish?(box) }
      return
    }
    if missedLoop { return }
    if box.width < 2 && box.height < 2, snapActive, let edges {
      let point = convert(e.locationInWindow, from: nil)
      guard let mark = edges.rulerMark(at: point) else { return }
      if case .object(let rect) = mark { box = rect }
      board.add(mark)
      return
    }
    if !box.isEmpty {
      board.add(.object(box))
      if let enclosingBox, snapActive {
        contraction.play(over: self, from: enclosingBox, to: box, ink: rulerInk(at: box.origin))
      }
    } else if box.width > 0 || box.height > 0 {
      board.add(.distance(box))
    }
  }

  override func draw(_ dirtyRect: NSRect) { drawRegion() }
}
