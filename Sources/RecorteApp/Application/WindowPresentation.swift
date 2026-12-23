import SwiftUI

extension AppController {
  @objc func presentPanel() {
    if panel == nil {
      let view = NSHostingView(
        rootView: Launcher(
          shortcuts: shortcuts, desktopHidden: { [weak self] in self?.desktop.isEmpty == false }
        ) { [weak self] i in self?.perform(i) })
      let w = RegionWindow(
        contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: .borderless,
        backing: .buffered, defer: false)
      w.hidesOnDeactivate = false
      w.title = "Recorte"
      w.isOpaque = false
      w.backgroundColor = .clear
      w.hasShadow = true
      w.level = .floating
      w.isReleasedWhenClosed = false
      w.contentView = view
      w.isMovableByWindowBackground = true
      w.dismiss = { [weak w] in w?.orderOut(nil) }
      let r = (item.button?.window?.screen ?? NSScreen.main ?? NSScreen.screens[0]).visibleFrame
      let x = item.button?.window?.frame.midX ?? r.midX
      w.setFrameOrigin(
        NSPoint(
          x: min(r.maxX - w.frame.width - 6, max(r.minX + 4, x - w.frame.width / 2)),
          y: r.maxY - w.frame.height - 5))
      panel = w
    }
    NSApp.activate(ignoringOtherApps: true)
    panel?.makeKeyAndOrderFront(nil)
  }
}
