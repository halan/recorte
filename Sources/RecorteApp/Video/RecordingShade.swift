import AppKit

/// Coordinates from the picker and Window Server use the top left of the main display.
enum RecordingGeometry {
  static func appKitFrame(_ rect: CGRect, mainTop: CGFloat) -> CGRect {
    CGRect(x: rect.minX, y: mainTop - rect.maxY, width: rect.width, height: rect.height)
  }

  static func opening(_ frame: CGRect, on display: CGRect) -> CGRect? {
    let visible = display.intersection(frame)
    guard !visible.isEmpty, visible != display else { return nil }
    return visible.offsetBy(dx: -display.minX, dy: -display.minY)
  }
}

/// Draw only outside the recorded pixels, including on systems without window exclusion.
final class RecordingShadeView: NSView {
  private(set) var opening = CGRect.zero
  private(set) var stopButton = CGRect.zero

  func update(opening: CGRect, stopButton: CGRect) {
    guard self.opening != opening || self.stopButton != stopButton else { return }
    self.opening = opening
    self.stopButton = stopButton
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.clear(bounds)
    context.setFillColor(NSColor.black.withAlphaComponent(0.5).cgColor)
    context.addRect(bounds)
    context.addRect(opening)
    context.fillPath(using: .evenOdd)
    // Keep the stop control legible even when it overlaps the selection.
    if !stopButton.isEmpty {
      context.setBlendMode(.clear)
      context.addEllipse(in: stopButton)
      context.fillPath()
    }
  }
}

@MainActor final class RecordingShade {
  private(set) var currentFrame: CGRect?
  private(set) var panels: [CGDirectDisplayID: NSPanel] = [:]

  func update(_ target: RecordingTarget, button: NSStatusBarButton?) {
    guard let top = NSScreen.screens.first?.frame.maxY else {
      hide()
      return
    }
    var frame = RecordingGeometry.appKitFrame(target.selection, mainTop: top)
    var tracksWindow = false
    if #available(macOS 15, *), let id = target.window {
      guard let bounds = windowBounds(id) else {
        hide()
        return
      }
      frame = RecordingGeometry.appKitFrame(bounds, mainTop: top)
      tracksWindow = true
    }
    currentFrame = frame
    let stop = button.flatMap { button -> CGRect? in
      guard button.image != nil, let window = button.window, window.isVisible,
        let icon = button.cell?.imageRect(forBounds: button.bounds), !icon.isEmpty
      else { return nil }
      let box = window.convertToScreen(button.convert(icon, to: nil))
      return CGRect(x: box.midX - 9, y: box.midY - 9, width: 18, height: 18)
    }
    var visible = Set<CGDirectDisplayID>()
    for screen in NSScreen.screens {
      guard
        let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
          .uint32Value,
        tracksWindow || id == target.display,
        let opening = RecordingGeometry.opening(frame, on: screen.frame)
      else { continue }
      visible.insert(id)
      let panel = panels[id] ?? makePanel(screen.frame)
      panels[id] = panel
      if panel.frame != screen.frame { panel.setFrame(screen.frame, display: false) }
      let stopButton = stop.map { panel.convertFromScreen($0) } ?? .zero
      (panel.contentView as? RecordingShadeView)?.update(opening: opening, stopButton: stopButton)
      if !panel.isVisible { panel.orderFrontRegardless() }
    }
    for id in panels.keys where !visible.contains(id) { panels.removeValue(forKey: id)?.close() }
  }

  func hide() {
    currentFrame = nil
    for panel in panels.values { panel.close() }
    panels.removeAll()
  }

  private func windowBounds(_ id: CGWindowID) -> CGRect? {
    guard let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]],
      let window = windows.first, window[kCGWindowIsOnscreen as String] as? Bool == true,
      let bounds = window[kCGWindowBounds as String] as? NSDictionary
    else { return nil }
    return CGRect(dictionaryRepresentation: bounds)
  }

  private func makePanel(_ frame: CGRect) -> NSPanel {
    let panel = NSPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.isReleasedWhenClosed = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    panel.animationBehavior = .none
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary,
    ]
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    panel.contentView = RecordingShadeView(frame: CGRect(origin: .zero, size: frame.size))
    return panel
  }
}
