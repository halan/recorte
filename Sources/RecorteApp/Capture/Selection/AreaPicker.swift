import Capture
import ScreenCaptureKit
import SwiftUI

class RegionWindow: NSPanel {
  var dismiss: (() -> Void)?
  override var canBecomeKey: Bool { !ignoresMouseEvents }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if let region = contentView as? RegionView,
      event.keyCode == 53
        || (region.ruler && event.modifierFlags.contains(.command)
          && ["c", "s", "z"].contains(event.charactersIgnoringModifiers?.lowercased() ?? ""))
    {
      region.keyDown(with: event)
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  override func keyDown(with e: NSEvent) {
    if e.keyCode == 53 { dismiss?() } else { super.keyDown(with: e) }
  }
}
@MainActor final class AreaPicker {
  var rememberSelection: ((CGRect) -> Void)?
  var switchCommand: ((AppCommand) -> Void)?
  var excludedWindowIDs: () -> [CGWindowID] = { [] }
  var screenAccessLost: (() -> Void)?
  var recording = false
  var recordingInsertion = false
  var pickingWindow = false
  var recordingMode: RecordingMode?
  var cameraEnabled = false
  let timing = RecordingTiming()
  var recordingInputs: RecordingInputs?
  var recordingWindow: CGWindowID?
  var allInOne = false
  var smartEnabled = false
  var previous: CGRect?
  var ruler = false
  var deliverObjects: (([RulerCrop], NSScreen) -> Void)?
  var chosenMode = AppCommand.area
  private(set) var autoScrollPoint: CGPoint?
  var frozenCrop: CGImage?
  var freeze = false
  var fixed: CGSize?
  private enum Phase { case preparing, selecting, background, finished }
  private var phase = Phase.preparing
  var isFinished: Bool { phase == .finished }
  var windows = [RegionWindow]()
  func configureRecording(_ view: RegionView) {
    view.recordingInsertion = recordingInsertion
    view.recordingTiming = timing
    if recordingInputs == nil { recordingInputs = RecordingInputs() }
    view.inputChanged = { [weak self, weak view] in
      guard let self, let view, !self.isFinished else { return }
      self.recordingInputs?.update(view, picker: self)
    }
    view.recordAction = { [weak self, weak view] mode in
      guard let self, let view, !self.isFinished else { return }
      guard mode == .gif || self.recordingInputs?.review(view, picker: self) == true else { return }
      self.cameraEnabled = mode != .gif && view.cameraChoice.enabled && view.selectedRecordingWindow == nil
      self.recordingMode = mode
      self.recordingWindow = view.selectedRecordingWindow
      view.finish?(view.box)
    }
  }

  func start(scrolling: Bool, finish: @escaping (CGRect?, NSScreen?) -> Void) {
    // Taking keyboard focus for selection must preserve the order of document windows.
    let top = NSScreen.screens.first!.frame.maxY
    for screen in NSScreen.screens {
      let w = RegionWindow(
        contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false, screen: nil)
      w.hidesOnDeactivate = false
      w.becomesKeyOnlyIfNeeded = false
      // The shade is a full-display overlay. Only the finished capture animates.
      w.animationBehavior = .none
      w.hasShadow = false
      w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
      w.setFrame(screen.frame, display: false, animate: false)
      w.isOpaque = false
      w.backgroundColor = .clear
      // Keep selection above normal windows without using the screen saver level.
      w.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
      w.isReleasedWhenClosed = false
      let view = RegionView(frame: CGRect(origin: .zero, size: screen.frame.size))
      view.scrolling = scrolling
      view.smartEnabled = (smartEnabled || scrolling) && fixed == nil
      if view.smartEnabled {
        view.startScroll = { [weak self, weak view] target in
          guard let self, let view, !self.isFinished else { return }
          self.chosenMode = .scrolling
          if scrolling {
            let point = view.scrollAnchor(in: target)
            self.autoScrollPoint = CGPoint(
              x: screen.frame.minX + point.x, y: top - screen.frame.minY - point.y)
          }
          view.finish?(target)
        }
      }
      view.choosingWindow = pickingWindow
      view.fixed = fixed
      view.ruler = ruler
      view.freeze = ruler || freeze
      if ruler {
        view.revealRulerHints()
        view.confirmRulerAccess = { [weak self, weak view] in
          guard let self, !self.isFinished else { return false }
          guard ScreenAccessProbe.check() else {
            view?.finish?(nil)
            self.screenAccessLost?()
            return false
          }
          return true
        }
        view.captureObjects = { [weak self, weak view] crops in
          guard let self, !self.isFinished, let deliver = self.deliverObjects else { return }
          view?.finish?(nil)
          deliver(crops, screen)
        }
        view.sendRulerBehind = { [weak self] in self?.toggleRulerBackground() }
      }
      view.finish = { [weak self, weak view] box in
        guard let self, !self.isFinished else { return }
        self.phase = .finished
        if !self.cameraEnabled { self.recordingInputs?.cancel() }
        self.preparation?.cancel()
        MainActor.assumeIsolated { GuidedTour.shared.dismiss() }
        if self.pickingWindow { self.recordingWindow = view?.selectedRecordingWindow }
        if let box, let view, view.freeze, [.area, .text].contains(self.chosenMode) {
          self.frozenCrop = view.frozenOutput(in: box)
        }
        for window in self.windows {
          (window.contentView as? RegionView)?.smart.clear(reset: true)
          window.orderOut(nil)
          window.close()
        }
        self.windows = []
        let global = box.map {
          CGRect(
            x: screen.frame.minX + $0.minX, y: top - screen.frame.minY - $0.maxY, width: $0.width,
            height: $0.height)
        }
        finish(global, screen)
      }
      if allInOne || recording {
        view.freeze = freeze
        view.beginSelection = { [weak self, weak view] in
          guard let self, let view else { return }
          for window in self.windows {
            if let other = window.contentView as? RegionView, other !== view, other.reviewing {
              other.resetSelection()
            }
          }
        }
        if recording {
          configureRecording(view)
        } else {
          view.remember = { [weak self] box in
            self?.rememberSelection?(
              CGRect(
                x: screen.frame.minX + box.minX,
                y: top - screen.frame.minY - box.maxY, width: box.width, height: box.height))
          }
          view.switchMode = { [weak view, weak self] mode in
            guard let self, let view, !self.isFinished else { return }
            if view.reviewing && mode.acceptsSelection {
              self.chosenMode = mode
              view.finish?(view.box)
              return
            }
            if mode == .area {
              view.resetSelection()
              return
            }
            view.finish?(nil)
            let switchCommand = self.switchCommand
            DispatchQueue.main.async { switchCommand?(mode) }
          }
          let strip = NSHostingView(
            rootView: CaptureStrip { [weak view] id in view?.switchMode?(id) })
          let size = strip.fittingSize
          strip.frame = CGRect(
            x: (view.bounds.width - size.width) / 2,
            y: screen.visibleFrame.minY - screen.frame.minY + 15, width: size.width,
            height: size.height)
          view.addSubview(strip)
          view.strip = strip
        }
        if let previous {
          let local = CGRect(
            x: previous.minX - screen.frame.minX,
            y: top - screen.frame.minY - previous.maxY, width: previous.width,
            height: previous.height)
          if view.bounds.contains(local) {
            view.box = local
            view.review()
          }
        }
      }
      w.dismiss = { [weak self, weak view] in if self?.isFinished == false { view?.finish?(nil) } }
      w.acceptsMouseMovedEvents = true
      w.contentView = view
      windows.append(w)
      w.makeFirstResponder(view)
      let position = w.mouseLocationOutsideOfEventStream
      if view.bounds.contains(position) { view.pointer = position }
      w.displayIfNeeded()
    }
    prepareSelection()
  }

  private var generation = 0
  private var preparation: Task<Void, Never>?
  var inBackground: Bool { phase == .background }

  func toggleRulerBackground() {
    let views = windows.compactMap { $0.contentView as? RegionView }
    guard ruler, !isFinished, !views.isEmpty, views.allSatisfy({ !$0.dragging && !$0.cropping })
    else { return }
    if !inBackground && !views.contains(where: { !$0.board.marks.isEmpty }) {
      windows.first?.dismiss?()
      return
    }
    generation += 1
    preparation?.cancel()
    phase = inBackground ? .preparing : .background
    if inBackground {
      for view in views { view.setBackgroundMode(true); view.window?.orderFrontRegardless() }
    } else {
      prepareSelection()
    }
  }

  // ScreenCaptureKit can require consent after the initial Core Graphics check.
  // Never make a full-display panel visible or key while reading the desktop.
  private func prepareSelection() {
    for window in windows { window.orderOut(nil) }
    let attempt = generation
    preparation = Task { @MainActor [weak self] in
      guard let self, !self.isFinished, !Task.isCancelled else { return }
      let gate = SelectionPreparation()
      guard
        await gate.prepare(
          notifications: NSWorkspace.shared.notificationCenter,
          preflight: {
            let granted = await ScreenAccessProbe.checkAsync()
            guard !Task.isCancelled else { return false }
            guard granted else {
              self.screenAccessLost?()
              return false
            }
            return true
          },
          load: { try await self.loadSnapshots() },
          cancel: { [weak self] in
            guard let self, self.generation == attempt else { return }
            self.windows.first?.dismiss?()
          }
        )
      else { return }
      guard self.phase == .preparing, !Task.isCancelled else { return }
      self.phase = .selecting
      for window in self.windows {
        guard let view = window.contentView as? RegionView else { continue }
        if self.ruler { view.setBackgroundMode(false) }
        let position = window.mouseLocationOutsideOfEventStream
        if view.bounds.contains(position) { view.hover(at: position) }
        if self.pickingWindow { view.highlightWindow(at: position) }
        window.displayIfNeeded()
        window.orderFrontRegardless()
      }
      let selected = self.windows.first { ($0.contentView as? RegionView)?.reviewing == true }
      let pointer = self.windows.first { $0.frame.contains(NSEvent.mouseLocation) }
      let active = selected ?? pointer ?? self.windows.first
      active?.makeKey()
      if let view = active?.contentView { active?.makeFirstResponder(view) }
      (active?.contentView as? RegionView)?.installGuideTargets()
    }
  }

  @MainActor
  private func loadSnapshots() async throws {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    try Task.checkCancellation()
    let ids = Set(self.windows.map { CGWindowID($0.windowNumber) } + self.excludedWindowIDs())
    let exclude = content.windows.filter { ids.contains($0.windowID) }
    for w in self.windows {
      guard let screen = NSScreen.screens.first(where: { $0.frame == w.frame }),
        let view = w.contentView as? RegionView,
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
          as? NSNumber,
        let display = content.displays.first(where: { $0.displayID == number.uint32Value })
      else { throw CancellationError() }
      if self.recording || self.pickingWindow {
        view.recordableWindows = content.windows.compactMap { item in
          guard item.windowLayer == 0, !ids.contains(item.windowID), item.frame.width >= 4,
            item.frame.height >= 4,
            let top = NSScreen.screens.first?.frame.maxY
          else { return nil }
          let frame = CGRect(
            x: item.frame.minX - screen.frame.minX,
            y: top - item.frame.maxY - screen.frame.minY, width: item.frame.width,
            height: item.frame.height)
          let visible = self.pickingWindow ? view.bounds.intersects(frame) : view.bounds.contains(frame)
          return visible ? (item.windowID, frame) : nil
        }
      }
      if pickingWindow { continue }
      if view.smartEnabled, PermissionPane.accessibility.allowed {
        let displayFrame = CGRect(
          x: screen.frame.minX, y: NSScreen.screens[0].frame.maxY - screen.frame.maxY,
          width: screen.frame.width, height: screen.frame.height)
        let windows = content.windows.compactMap { item -> (pid_t, CGRect)? in
          guard item.windowLayer == 0, !ids.contains(item.windowID),
            let pid = item.owningApplication?.processID
          else { return nil }
          return (pid, item.frame)
        }
        view.smart.configure(display: displayFrame, windows: windows)
      }
      let cfg = SCStreamConfiguration()
      cfg.width = Int(screen.frame.width * screen.backingScaleFactor)
      cfg.height = Int(screen.frame.height * screen.backingScaleFactor)
      cfg.showsCursor = false
      let filter = SCContentFilter(display: display, excludingWindows: exclude)
      let image = try await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: cfg)
      try Task.checkCancellation()
      view.snapshot = image
      view.needsDisplay = true
    }
  }
}

/// Any focus change during the system read invalidates this attempt, even if
/// the consent agent returns focus and supplies an image after a grant.
@MainActor
final class SelectionPreparation {
  private var interrupted = false

  func prepare(
    notifications: NotificationCenter, preflight: () async -> Bool,
    load: () async throws -> Void, cancel: @escaping @MainActor @Sendable () -> Void
  ) async -> Bool {
    let token = notifications.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, !self.interrupted else { return }
        self.interrupted = true
        cancel()
      }
    }
    defer { notifications.removeObserver(token) }
    do {
      try Task.checkCancellation()
      guard await preflight(), !interrupted, !Task.isCancelled else { throw CancellationError() }
      try await load()
      try Task.checkCancellation()
      guard !interrupted, await preflight(), !interrupted, !Task.isCancelled else {
        throw CancellationError()
      }
      return true
    } catch {
      if !Task.isCancelled && !interrupted { cancel() }
      return false
    }
  }
}
