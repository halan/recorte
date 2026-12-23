import AVFoundation
import SwiftUI
import MacAdapters
import OSLog

extension PermissionPane {
  // This probe locates the list container. It is not a placement anchor.
  static let firstRowDepth: CGFloat = 124

  // Window-local AppKit coordinates. Ignore individual rows and the enclosing scroll area.
  static func firstListDepth(_ ancestors: [CGRect], in size: CGSize) -> CGFloat? {
    firstList(ancestors, in: size).map { size.height - $0.minY }
  }

  static func firstList(_ ancestors: [CGRect], in size: CGSize) -> CGRect? {
    ancestors.first { rect in
      rect.width >= 300 && rect.height >= 60 && rect.minY >= 0
        && (60...firstRowDepth).contains(size.height - rect.maxY)
        && (0...40).contains(size.width - rect.maxX)
        && rect.contains(CGPoint(x: size.width - 80, y: size.height - firstRowDepth))
    }
  }

  // Before trust is granted we cannot inspect the Accessibility list.
  // Reserve the bottom gap for the whole flight or use the Settings sidebar.
  func besideList(settings: CGRect, visible: CGRect) -> Bool {
    self == .accessibility && settings.minY - visible.minY < 180
  }

  // Prefer the measured bottom. Without Accessibility, reserve the lower
  // part of a compact pane for the guide and stop before the audio-only
  // section on tall panes. The standard fixture ends at 447 pt (eight rows).
  func position(size: CGSize, settings: CGRect, visible: CGRect, listDepth: CGFloat? = nil) -> CGRect {
    let beside = besideList(settings: settings, visible: visible)
    let x = beside ? settings.minX + 150 - size.width : settings.maxX - size.width - 12
    let bottom =
      beside ? settings.minY + 52 : settings.minY - size.height - PermissionArrow.peakAboveCard - 12
    let estimatedDepth = min(447, max(0, settings.height * 0.8 - 100).rounded())
    let topInset = (listDepth ?? estimatedDepth) + PermissionArrow.peakAboveCard + 17
    let y =
      self == .screen
      ? settings.maxY - topInset - size.height
      : bottom
    return CGRect(
      x: max(visible.minX, min(x, visible.maxX - size.width)),
      y: max(visible.minY + 8, min(y, visible.maxY - size.height - 44)),
      width: size.width, height: size.height)
  }
}

@MainActor
final class PermissionGuide {
  static let shared = PermissionGuide(
    screenListDepth: { await readScreenListDepth(in: $0) },
    screenSample: { frame in
      guard let app = NSWorkspace.shared.frontmostApplication,
        app.bundleIdentifier == "com.apple.systempreferences",
        let top = NSScreen.screens.first?.frame.maxY
      else { return nil }
      let bounds = CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
      return await ScreenListSample.read(pid: app.processIdentifier, bounds: bounds)
    }, screenHint: ScreenGrantHistory.deniedHint, pollScreen: ScreenAccessProbe.checkAsync)

  // Geometry only. Never prompt for Accessibility to locate a permission.
  private static func readScreenListDepth(in frame: CGRect) async -> CGFloat? {
    guard let app = NSWorkspace.shared.frontmostApplication,
      app.bundleIdentifier == "com.apple.systempreferences",
      let top = NSScreen.screens.first?.frame.maxY
    else { return nil }
    let bounds = CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
    let point = CGPoint(x: bounds.maxX - 80, y: bounds.minY + PermissionPane.firstRowDepth)
    let ancestors = await SelectionGeometryReader.ancestors(
      pid: app.processIdentifier, point: point, display: bounds)
    return PermissionPane.firstListDepth(ancestors, in: bounds.size)
  }

  private var beside = false
  private var watcher: Task<Void, Never>?
  private(set) var panel: NSPanel?
  private(set) var overlay: NSPanel?
  private(set) var summary: NSPanel?
  private(set) var report: PermissionReport?
  private var completion: ((Set<PermissionPane>) -> Void)?
  private let pollScreen: (() async -> Bool)?
  private let allowed: (PermissionPane) -> Bool
  private let launch: (URL) -> Bool
  private let destination: () -> (CGRect, CGRect)?
  private let automaticDelay: () -> Duration?
  private(set) weak var dragSource: AppDragHandle.Source?
  private let screenListDepth: (CGRect) async -> CGFloat?
  private(set) var recovery: ScreenListRecovery?
  private let screenSample: (CGRect) async -> ScreenListSample?
  private let screenHint: () -> ScreenGrantHistory.Hint

  init(
    automaticDelay: @escaping () -> Duration? = {
      NSWorkspace.shared.isVoiceOverEnabled ? nil : .milliseconds(1750)
    },
    screenListDepth: @escaping (CGRect) async -> CGFloat? = { _ in nil },
    screenSample: @escaping (CGRect) async -> ScreenListSample? = { _ in nil },
    screenHint: @escaping () -> ScreenGrantHistory.Hint = { .normal },
    pollScreen: (() async -> Bool)? = nil,
    allowed: @escaping (PermissionPane) -> Bool = { $0.allowed },
    launch: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) },
    destination: @escaping () -> (CGRect, CGRect)? = { PermissionGuide.settingsDestination() }
  ) {
    self.automaticDelay = automaticDelay
    self.screenListDepth = screenListDepth
    self.screenSample = screenSample
    self.screenHint = screenHint
    self.pollScreen = pollScreen
    self.allowed = allowed
    self.launch = launch
    self.destination = destination
  }

  private func hideCard() {
    recovery = nil
    dragSource = nil
    if let overlay {
      (overlay.contentView as? PermissionArrow)?.stop()
      panel?.removeChildWindow(overlay)
      overlay.orderOut(nil)
    }
    overlay = nil
    panel?.orderOut(nil)
    panel = nil
  }

  func dismiss() {
    let completed = completion
    let granted = report?.granted ?? []
    completion = nil
    watcher?.cancel()
    watcher = nil
    hideCard()
    summary?.orderOut(nil)
    summary = nil
    report = nil
    completed?(granted)
  }

  func open(_ pane: PermissionPane) {
    if allowed(pane) { _ = launch(pane.url); return }
    show(pane == .accessibility ? [.screen, .accessibility] : [pane])
  }

  func show(_ panes: [PermissionPane], completion: ((Set<PermissionPane>) -> Void)? = nil) {
    dismiss()
    self.completion = completion
    let delay = automaticDelay()
    let state = PermissionReport(panes, granted: Set(panes.filter(allowed)), automatic: delay != nil)
    state.restoresSelection = completion != nil && !panes.contains(.accessibility)
    report = state
    let window = GuidePanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    window.backgroundColor = .clear
    window.isOpaque = false
    window.hasShadow = true
    window.isMovableByWindowBackground = true
    window.hidesOnDeactivate = false
    window.dismissGuide = { [weak self] in self?.dismiss() }
    let view = NSHostingView(
      rootView: PermissionSummary(
        report: state,
        allow: { [weak self] pane in self?.allow(pane) }, dismiss: window.dismissGuide))
    window.contentView = view
    window.setContentSize(view.fittingSize)
    window.center()
    summary = window
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    window.displayIfNeeded()

    // Show the reason first. A single screen request can lead directly to the
    // drop target. Never choose a row on the user's behalf in a multi-input hub.
    guard state.openingScreenSettings, let delay else { return }
    window.lostFocus = { [weak self, weak state] in
      guard let self, let state, self.report === state, state.openingScreenSettings else { return }
      self.watcher?.cancel()
      state.openingScreenSettings = false
    }
    watcher = Task { @MainActor [weak self] in
      do { try await Task.sleep(for: delay) } catch { return }
      guard let self, self.report === state, !Task.isCancelled else { return }
      guard self.summary?.isKeyWindow == true else {
        state.openingScreenSettings = false
        return
      }
      self.allow(.screen)
    }
  }

  // Open the privacy pane directly. A native request here could prepopulate
  // the list and put a system prompt in front of the drag target.
  func allow(_ pane: PermissionPane) {
    guard let report, report.panes.contains(pane), report.pending == nil else { return }
    watcher?.cancel()
    report.openingScreenSettings = false
    if allowed(pane) { returnToReport(); return }
    let source = report.frame(for: pane)
    report.pending = pane
    watcher = Task { @MainActor [weak self] in
      guard let self, !Task.isCancelled else { return }
      if let media = pane.media, AVCaptureDevice.authorizationStatus(for: media) == .notDetermined {
        _ = await AVCaptureDevice.requestAccess(for: media)
        if !Task.isCancelled { self.returnToReport() }
        return
      }
      let launched = self.launch(pane.url)
      guard !Task.isCancelled, self.report === report else { return }
      guard launched else { self.returnToReport(); return }
      var previous: CGRect?
      var previousVisible: CGRect?
      var attempts = 0
      var measurements = 0
      var initialCardOrigin: CGPoint?
      var nextSample = ContinuousClock.now
      var nextCheck = ContinuousClock.now
      while !Task.isCancelled {
        if self.dragSource?.isDragging == true {
          try? await Task.sleep(for: .milliseconds(200))
          continue
        }
        if pane != .screen || ContinuousClock.now >= nextCheck {
          let granted: Bool
          if pane == .screen, let poll = self.pollScreen {
            granted = await poll()
          } else {
            granted = self.allowed(pane)
          }
          guard !Task.isCancelled, self.report === report else { return }
          if self.dragSource?.isDragging == true { continue }
          if granted { self.returnToReport(confirmed: pane); return }
          // Keep tracking geometry smoothly while limiting background permission probes.
          nextCheck = .now + .seconds(1)
        }
        if let (frame, visible) = self.destination() {
          let moved = frame != previous || visible != previousVisible
          if moved {
            measurements = pane == .screen ? 6 : 0
            initialCardOrigin = nil
            self.recovery?.update(nil)
          }
          // The window may appear before the first list has finished loading.
          let retry = measurements > 0 && self.overlay != nil
          if pane.media == nil && (moved || retry) {
            let depth = pane == .screen ? await self.screenListDepth(frame) : nil
            guard !Task.isCancelled, self.report === report else { return }
            if self.dragSource?.isDragging == true { continue }
            measurements = depth == nil ? max(0, measurements - 1) : 0
            if previous == nil || self.beside != pane.besideList(settings: frame, visible: visible) {
              self.present(pane, settings: frame, visible: visible, from: source, listDepth: depth)
            } else if moved || depth != nil {
              self.position(pane, settings: frame, visible: visible, listDepth: depth)
            }
          }
          if let recovery = self.recovery, recovery.watching, self.overlay != nil,
            ContinuousClock.now >= nextSample
          {
            if initialCardOrigin == nil { initialCardOrigin = self.panel?.frame.origin }
            let sample = await self.screenSample(frame)
            guard !Task.isCancelled, self.recovery === recovery else { return }
            nextSample = .now + .milliseconds(500)
            guard self.dragSource?.isDragging != true, let current = self.destination(),
              current.0 == frame, current.1 == visible
            else {
              recovery.update(nil)
              continue
            }
            let watching = recovery.watching
            recovery.update(sample)
            if watching, recovery.adding, let sample, self.panel?.frame.origin == initialCardOrigin {
              self.position(pane, settings: frame, visible: visible, listDepth: sample.depth)
            }
          }
          previous = frame
          previousVisible = visible
        } else {
          attempts += 1
          if previous != nil || attempts >= 60 { self.returnToReport(); return }
        }
        try? await Task.sleep(for: .milliseconds(200))
      }
    }
  }

  private func returnToReport(confirmed: PermissionPane? = nil) {
    watcher?.cancel()
    watcher = nil
    hideCard()
    guard let report else { return }
    report.granted = Set(report.panes.filter { $0 == confirmed || allowed($0) })
    report.pending = nil
    if report.granted.count == report.panes.count { dismiss(); return }
    if NSApp.isActive { summary?.makeKeyAndOrderFront(nil) }
  }

  private static func settingsDestination() -> (CGRect, CGRect)? {
    guard let app = NSWorkspace.shared.frontmostApplication,
      app.bundleIdentifier == "com.apple.systempreferences",
      let frame = settingsFrame(app.processIdentifier),
      let display = NSScreen.screens.max(by: {
        let a = $0.frame.intersection(frame), b = $1.frame.intersection(frame)
        return a.width * a.height < b.width * b.height
      }), frame.intersects(display.visibleFrame)
    else { return nil }
    return (frame, display.visibleFrame)
  }

  private static func settingsFrame(_ pid: pid_t) -> CGRect? {
    guard let top = NSScreen.screens.first?.frame.maxY,
      let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
        as? [[String: Any]]
    else { return nil }
    for info in windows
    where info[kCGWindowOwnerPID as String] as? pid_t == pid
      && info[kCGWindowLayer as String] as? Int == 0
    {
      guard let bounds = info[kCGWindowBounds as String] as? NSDictionary,
        var frame = CGRect(dictionaryRepresentation: bounds), frame.width > 450
      else { continue }
      frame.origin.y = top - frame.maxY
      return frame
    }
    return nil
  }

  func present(
    _ pane: PermissionPane, settings: CGRect, visible: CGRect, from sourceRow: CGRect? = nil,
    listDepth: CGFloat? = nil
  ) {
    hideCard()
    let window = GuidePanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    window.level = .floating
    window.hidesOnDeactivate = false
    window.isMovableByWindowBackground = true
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = true
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    window.dismissGuide = { [weak self] in
      self?.returnToReport()
      if let summary = self?.summary {
        NSApp.activate(ignoringOtherApps: true)
        summary.makeKeyAndOrderFront(nil)
      }
    }
    beside = pane.besideList(settings: settings, visible: visible)
    let source = AppDragHandle.Source()
    dragSource = source
    let steps = ScreenListRecovery(pane == .screen ? screenHint() : .normal)
    recovery = steps
    let card = NSHostingView(
      rootView: PermissionCard(
        pane: pane, source: source, beside: beside,
        steps: steps,
        close: window.dismissGuide))
    window.contentView = card
    window.setContentSize(card.fittingSize)
    panel = window
    position(pane, settings: settings, visible: visible, listDepth: listDepth)
    let target = window.frame
    if let sourceRow, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      window.setFrameOrigin(
        CGPoint(
          x: sourceRow.midX - target.width / 2,
          y: sourceRow.midY - target.height / 2))
      window.orderFrontRegardless()
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.42
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        window.animator().setFrame(target, display: true)
      } completionHandler: { [weak self, weak window] in
        Task { @MainActor in
          guard let self, let window, self.panel === window else { return }
          self.attachArrow(to: window, source: source)
        }
      }
    } else {
      window.orderFrontRegardless()
      attachArrow(to: window, source: source)
    }
  }

  private func attachArrow(to window: NSPanel, source: NSView) {
    let row = window.convertToScreen(source.convert(source.bounds, to: nil))
    let frame =
      beside
      ? CGRect(
        x: window.frame.maxX - PermissionArrow.cardOverlap, y: row.midY - PermissionArrow.size.width / 2,
        width: PermissionArrow.size.height, height: PermissionArrow.size.width
      )
      : CGRect(
        origin: CGPoint(
          x: row.minX + 24 - PermissionArrow.size.width / 2,
          y: window.frame.maxY - PermissionArrow.cardOverlap),
        size: PermissionArrow.size)
    let arrow = PermissionArrow(frame: CGRect(origin: .zero, size: frame.size))
    arrow.pointsRight = beside
    let layer = NSPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    layer.level = .floating
    layer.hidesOnDeactivate = false
    layer.ignoresMouseEvents = true
    layer.isOpaque = false
    layer.hasShadow = false
    layer.backgroundColor = .clear
    layer.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
    layer.contentView = arrow
    layer.setAccessibilityElement(false)
    window.addChildWindow(layer, ordered: .above)
    layer.orderFrontRegardless()
    overlay = layer
    arrow.animate()
  }

  private func position(_ pane: PermissionPane, settings: CGRect, visible: CGRect, listDepth: CGFloat?) {
    guard let panel else { return }
    let frame = pane.position(
      size: panel.frame.size, settings: settings, visible: visible, listDepth: listDepth)
    panel.setFrame(frame, display: true)
    panel.contentView?.layoutSubtreeIfNeeded()
  }
}

private final class GuidePanel: NSPanel {
  var dismissGuide: () -> Void = {}
  var lostFocus: (() -> Void)?
  override func resignKey() {
    super.resignKey()
    lostFocus?()
  }
  override var canBecomeKey: Bool { true }
  override func cancelOperation(_ sender: Any?) { dismissGuide() }
}

private struct PermissionCard: View {
  static let width: CGFloat = 532
  let pane: PermissionPane
  let source: AppDragHandle.Source
  let beside: Bool
  let steps: ScreenListRecovery
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let close: () -> Void
  @State private var copied = false

  private var back: some View {
    Button(action: close) {
      Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
        .frame(width: 28, height: 28).background(.secondary.opacity(0.12), in: Circle())
    }
    .buttonStyle(.plain).accessibilityLabel(L("Recorte permissions")).keyboardShortcut(.cancelAction)
    .padding(.bottom, beside ? 0 : 8)
  }

  private var copyButton: some View {
    Button(copied ? L("Copied") : L("Copy app path")) {
      NSPasteboard.general.clearContents()
      copied = NSPasteboard.general.setString(AppDragHandle.applicationURL.path, forType: .string)
    }
    .help(L("Already listed? Turn on Recorte. Otherwise, use + and press ⇧⌘G to paste the app path."))
    .accessibilityHint(
      L("Already listed? Turn on Recorte. Otherwise, use + and press ⇧⌘G to paste the app path.")
    )
  }

  var body: some View {
    Group {
      if beside {
        VStack(alignment: .leading, spacing: 10) {
          back
          Text(L("Drag Recorte to the Accessibility list."))
            .font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
          HStack(spacing: 5) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: AppDragHandle.applicationURL.path))
              .resizable().frame(width: 28, height: 28)
            Text("Recorte").font(.system(size: 13, weight: .medium))
            Spacer(minLength: 0)
          }
          .padding(.leading, 6).frame(height: 44)
          .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
          .overlay(AppDragHandle(source: source))
          .accessibilityElement(children: .ignore).accessibilityLabel("Recorte")
          copyButton.controlSize(.small)
        }.padding(12).frame(width: 160)
      } else {
        HStack(alignment: .bottom, spacing: 14) {
          back
          VStack(alignment: .leading, spacing: 10) {
            if steps.hint != .normal {
              HStack(spacing: 8) {
                Text(steps.adding ? "2/2" : "1/2").font(.headline.monospacedDigit())
                  .foregroundStyle(Color.accentColor)
                ZStack(alignment: .leading) {
                  Text(
                    steps.hint == .changed
                      ? L(
                        "The app signature changed. If Recorte is on but still blocked after reopening, select it and click − first."
                      )
                      : L("Already on but still blocked after reopening? Select Recorte and click − first.")
                  )
                  .opacity(steps.adding ? 0 : 1).accessibilityHidden(steps.adding)
                  Text(L("Drag Recorte to the first list above to allow screen recording."))
                    .opacity(steps.adding ? 1 : 0).accessibilityHidden(!steps.adding)
                }
                .font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(steps.adding ? L("Back") : L("Next")) { steps.toggleStep() }
                  .keyboardShortcut(.return, modifiers: [])
              }
              .padding(.leading, 48)
              .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: steps.adding)
            } else {
              Text(
                pane == .screen
                  ? L("Drag Recorte to the first list above to allow screen recording.")
                  : L("Drag Recorte to the list above to allow accessibility access.")
              )
              .font(.system(size: 13, weight: .medium)).padding(.leading, 48)
              .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
              HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: AppDragHandle.applicationURL.path))
                  .resizable().frame(width: 32, height: 32)
                Text("Recorte").font(.system(size: 14, weight: .medium))
                Spacer()
              }
              .padding(.leading, 8).frame(height: 44)
              .overlay(AppDragHandle(source: source))
              .accessibilityElement(children: .ignore).accessibilityLabel("Recorte")
              copyButton
                .padding(.trailing, 10)
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
            .overlay(
              RoundedRectangle(cornerRadius: 9).strokeBorder(.secondary.opacity(0.2))
                .allowsHitTesting(false))
          }
        }
        .padding(.horizontal, 18).padding(.vertical, 18).frame(width: Self.width)
      }
    }
    .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 18))
    .overlay(
      RoundedRectangle(cornerRadius: 18).strokeBorder(.secondary.opacity(0.24))
        .allowsHitTesting(false))
  }
}

struct AppDragHandle: NSViewRepresentable {
  // Resolve the running app itself. Looking up its identifier can find an older build.
  static let applicationURL = Bundle.main.bundleURL.resolvingSymlinksInPath()
  static func draggingItem() -> NSDraggingItem {
    NSDraggingItem(pasteboardWriter: applicationURL as NSURL)
  }

  final class Source: NSView, NSDraggingSource {
    private static let log = Logger(subsystem: "local.halan.Recorte.studio", category: "PermissionDrag")
    private(set) var isDragging = false

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    // Freeze the source before the first dragged event. A late list
    // measurement must not move the icon out from under a pressed pointer.
    override func mouseDown(with event: NSEvent) { isDragging = true }
    override func mouseUp(with event: NSEvent) { isDragging = false }
    override func mouseDragged(with event: NSEvent) {
      let point = convert(event.locationInWindow, from: nil)
      let item = AppDragHandle.draggingItem()
      item.setDraggingFrame(
        CGRect(x: point.x - 24, y: point.y - 24, width: 48, height: 48),
        contents: NSWorkspace.shared.icon(forFile: AppDragHandle.applicationURL.path))
      isDragging = true
      beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
      // Only record the match, never the path or any clipboard contents.
      let value = session.draggingPasteboard.string(forType: .fileURL)
      let matches =
        value.flatMap(URL.init(string:))?.resolvingSymlinksInPath() == AppDragHandle.applicationURL
      Self.log.notice("Dragging running application: \(matches, privacy: .public)")
    }

    func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
      isDragging = false
      // A successful drop is not a permission grant. Keep checking effective access.
      Self.log.notice("Drop accepted: \(!operation.isEmpty, privacy: .public)")
    }
    func draggingSession(
      _ session: NSDraggingSession,
      sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation { .copy }
  }
  let source: Source
  func makeNSView(context: Context) -> Source { source }
  func updateNSView(_ view: Source, context: Context) {}
}
