import SwiftUI

@MainActor func info(_ message: String, _ details: String = "") {
  NSApp.activate(ignoringOtherApps: true)
  let a = NSAlert()
  a.messageText = message
  a.informativeText = details
  a.runModal()
}
@MainActor func host<V: View>(_ view: V, _ title: String) -> NSWindow {
  let root = NSHostingView(rootView: view)
  let w = NSWindow(
    contentRect: NSRect(origin: .zero, size: root.fittingSize),
    styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
  w.contentView = root
  w.title = title
  w.isReleasedWhenClosed = false
  w.center()
  return w
}
