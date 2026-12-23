import ScreenCaptureKit
import SwiftUI

struct WorkflowStep: Identifiable {
  let id = UUID()
  let image: CGImage
  let point: CGPoint
  var caption: String

  func marked() throws -> CGImage {
    guard
      let context = CGContext(
        data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    let w = CGFloat(image.width), h = CGFloat(image.height)
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let radius = min(30, max(8, min(w, h) / 28))
    let ring = CGRect(
      x: point.x * w - radius, y: (1 - point.y) * h - radius, width: radius * 2, height: radius * 2)
    context.setLineWidth(7)
    context.setStrokeColor(CGColor(gray: 1, alpha: 1))
    context.strokeEllipse(in: ring)
    context.setLineWidth(4)
    context.setStrokeColor(CGColor(red: 0.95, green: 0.21, blue: 0.09, alpha: 1))
    context.strokeEllipse(in: ring)
    guard let result = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
    return result
  }

  static func export(_ steps: [Self], to folder: URL) throws -> URL {
    try writeCollection(in: folder, name: "Workflow") { destination in
      var guide = "# " + L("Capture workflow") + "\n"
      for (i, step) in steps.enumerated() {
        let name = "step-\(i+1).png"
        guard let bytes = try step.marked().pngData() else { throw CocoaError(.fileWriteUnknown) }
        try bytes.write(to: destination.appendingPathComponent(name))
        guide += "\n## \(i+1). \(step.caption)\n\n![\(i+1)](\(name))\n"
      }
      try guide.write(to: destination.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
    }
  }
}

@MainActor final class RegionMonitor: ObservableObject {
  @Published var current: CGImage?
  @Published var steps: [WorkflowStep] = []
  private var generation = 0
  @Published var paused = false {
    didSet {
      generation += 1
      if !paused { current = nil }
    }
  }
  @Published var message = ""
  @Published var index = 0
  let workflow: Bool
  private var work: Task<Void, Never>?
  private var clicks: Timer?
  weak var window: NSWindow?

  // Minimizing before the first frame pauses sampling, so Resume must work without an image.
  var canTogglePause: Bool { message.isEmpty && (paused || current != nil) }

  init(workflow: Bool) { self.workflow = workflow }
  var ensureScreenAccess: () -> Bool = ScreenAccessProbe.check
  func togglePause() {
    guard !paused || ensureScreenAccess() else { return }
    paused.toggle()
  }
  func stop() {
    clicks?.invalidate()
    clicks = nil
    work?.cancel()
    work = nil
    current = nil
  }

  func record(point: CGPoint, in box: CGRect) {
    guard workflow, !paused, let current, box.contains(point), !box.isEmpty else { return }
    let normalized = CGPoint(x: (point.x - box.minX) / box.width, y: (point.y - box.minY) / box.height)
    let caption = L("Click") + " (\(Int(normalized.x*box.width)), \(Int(normalized.y*box.height)))"
    steps.append(WorkflowStep(image: current, point: normalized, caption: caption))
    index = steps.count - 1
    if steps.count >= 50 || steps.count * current.bytesPerRow * current.height >= 256_000_000 {
      paused = true
      message = L("Remove a step to continue.")
    }
  }

  static func excludedIDs(_ windows: [NSWindow]) -> Set<CGWindowID> {
    Set(windows.compactMap { $0 is MonitorWindow && $0.windowNumber > 0 ? CGWindowID($0.windowNumber) : nil })
  }

  func start(box: CGRect, displayID: CGDirectDisplayID, scale: CGFloat) {
    let top = NSScreen.screens.first?.frame.maxY ?? 0
    if workflow {
      var down = false
      clicks = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] timer in
        guard let self else { timer.invalidate(); return }
        MainActor.assumeIsolated {
          let pressed = NSEvent.pressedMouseButtons & 1 == 1
          defer { down = pressed }
          let p = NSEvent.mouseLocation
          guard pressed && !down, self.window?.frame.contains(p) == false,
            self.window?.isVisible == true
          else { return }
          self.record(point: CGPoint(x: p.x, y: top - p.y), in: box)
        }
      }
    }
    work = Task { [weak self] in
      do {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first(where: { $0.displayID == displayID }),
          display.frame.contains(box), box.width >= 2, box.height >= 2,
          let window = self?.window, window.windowNumber > 0
        else { throw RecordingFailure.target }
        let ids = Self.excludedIDs(NSApp.windows)
        let excluded = content.windows.filter { ids.contains($0.windowID) }
        guard excluded.contains(where: { $0.windowID == CGWindowID(window.windowNumber) })
        else { throw RecordingFailure.target }
        let filter = SCContentFilter(display: display, excludingWindows: excluded)
        let config = SCStreamConfiguration()
        config.sourceRect = box.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        config.width = Int((box.width * scale).rounded())
        config.height = Int((box.height * scale).rounded())
        config.showsCursor = false
        while !Task.isCancelled, let self {
          guard CGDisplayIsOnline(displayID) != 0, CGDisplayBounds(displayID) == display.frame else {
            throw RecordingFailure.target
          }
          if !self.paused && self.window?.isVisible == true && self.window?.isMiniaturized == false {
            let request = self.generation
            let frame = try await SCScreenshotManager.captureImage(
              contentFilter: filter, configuration: config)
            try Task.checkCancellation()
            if request == self.generation && !self.paused { self.current = frame }
          }
          try await Task.sleep(for: .milliseconds(180))
        }
      } catch {
        if !Task.isCancelled {
          self?.message = error.localizedDescription
          self?.paused = true
          self?.stop()
        }
      }
    }
  }
}

struct RegionPanel: View {
  @ObservedObject var model: RegionMonitor
  var body: some View {
    VStack(spacing: 10) {
      ZStack {
        Color.black
        if model.workflow && model.paused && model.steps.indices.contains(model.index),
          let image = try? model.steps[model.index].marked()
        {
          Image(decorative: image, scale: 1).resizable().scaledToFit()
        } else if let current = model.current {
          Image(decorative: current, scale: 1).resizable().scaledToFit()
        } else if model.message.isEmpty {
          ProgressView()
        }
      }.accessibilityElement().accessibilityLabel(model.workflow ? L("Capture workflow") : L("Live Pin"))
      if !model.message.isEmpty { Text(model.message).fixedSize(horizontal: false, vertical: true) }
      if model.workflow, model.paused, model.steps.indices.contains(model.index) {
        HStack {
          Stepper(
            "\(model.index+1) / \(model.steps.count)", value: $model.index, in: 0...(model.steps.count - 1)
          )
          .fixedSize()
          TextField(
            L("Step"),
            text: Binding(
              get: {
                model.steps.indices.contains(model.index) ? model.steps[model.index].caption : ""
              },
              set: { value in
                if model.steps.indices.contains(model.index) { model.steps[model.index].caption = value }
              }))
          Button {
            model.steps.remove(at: model.index)
            model.index = max(0, model.index - 1)
            if model.current != nil { model.message = "" }
          } label: {
            Image(systemName: "trash")
          }.accessibilityLabel(L("Delete"))
        }.padding(.horizontal)
      }
      HStack {
        Circle().fill(model.paused ? Color.secondary : .red).frame(width: 9, height: 9)
        if model.workflow {
          Text("\(model.steps.count)").monospacedDigit()
            .accessibilityLabel(L("%ld images", model.steps.count))
        }
        Spacer()
        Button(model.paused ? L("Resume") : L("Pause")) { model.togglePause() }
          .disabled(!model.canTogglePause)
        if model.workflow {
          Button(L("Export…")) {
            guard let folder = outputDirectory() else { return }
            do {
              let result = try WorkflowStep.export(model.steps, to: folder)
              NSWorkspace.shared.activateFileViewerSelecting([result])
            } catch { NSApp.presentError(error) }
          }.disabled(!model.paused || model.steps.isEmpty)
        }
      }.padding(.horizontal).padding(.bottom, 10)
    }
  }
}

final class MonitorWindow: NSWindow {
  var monitor: RegionMonitor?
  override func performClose(_ sender: Any?) {
    if let monitor, !monitor.steps.isEmpty {
      let alert = NSAlert()
      alert.messageText = L("Discard the steps in this window?")
      alert.addButton(withTitle: L("Cancel"))
      alert.addButton(withTitle: L("Discard"))
      monitor.paused = true
      guard alert.runModal() == .alertSecondButtonReturn else { return }
    }
    super.performClose(sender)
  }
  override func close() { monitor?.stop(); super.close() }
  override func miniaturize(_ sender: Any?) { monitor?.paused = true; super.miniaturize(sender) }
}

extension AppController {
  func watchRegion(workflow: Bool) {
    if let window = windows.openWindows.compactMap({ $0 as? MonitorWindow }).first {
      windows.present(window)
      return
    }
    guard ensureScreenAccess() else { return }
    let area = makeAreaPicker()
    picker = area
    area.start(scrolling: false) { [weak self, weak area] box, screen in
      guard let self, self.picker === area else { return }
      self.picker = nil
      guard let box, let screen,
        let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
        self.ensureScreenAccess()
      else { return }
      let model = RegionMonitor(workflow: workflow)
      model.ensureScreenAccess = { [weak self] in self?.ensureScreenAccess() == true }
      let panel = MonitorWindow(
        contentRect: CGRect(x: 0, y: 0, width: 480, height: 325),
        styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
      panel.title = workflow ? L("Capture workflow") : L("Live Pin")
      panel.monitor = model
      model.window = panel
      panel.level = .floating
      panel.contentView = NSHostingView(rootView: RegionPanel(model: model))
      panel.contentMinSize = workflow ? CGSize(width: 370, height: 250) : CGSize(width: 200, height: 135)
      panel.center()
      self.presentWindow(panel)
      model.start(box: box, displayID: display.uint32Value, scale: screen.backingScaleFactor)
    }
  }
}
