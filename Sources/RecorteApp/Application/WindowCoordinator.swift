import AppKit

/// Own document and utility windows until they close, including time spent minimized.
@MainActor
final class WindowCoordinator: NSObject, NSWindowDelegate {
  private var order = WindowOrder<NSWindow>()
  var openWindows: [NSWindow] { order.items }

  func present(_ window: NSWindow) {
    window.isReleasedWhenClosed = false
    window.delegate = self
    order.open(window)
    updateDockPresence()
    restore(window)
  }

  func windowDidBecomeKey(_ notification: Notification) {
    guard let window = notification.object as? NSWindow else { return }
    order.focus(window.sheetParent ?? window)
  }

  func windowWillClose(_ notification: Notification) {
    guard let window = notification.object as? NSWindow else { return }
    order.close(window)
    // Replacing one window with another in the same event should not flicker the Dock.
    DispatchQueue.main.async { [weak self] in self?.updateDockPresence() }
  }

  @discardableResult
  func reopen() -> Bool {
    guard let window = order.target(isMinimized: { $0.isMiniaturized }) else { return false }
    restore(window)
    return true
  }

  func dockMenu() -> NSMenu? {
    guard order.needsDockIcon else { return nil }
    let menu = NSMenu()
    let titles = Dictionary(grouping: order.registrationOrder, by: \.title)
    for window in order.items.reversed() {
      var label = window.title
      if let group = titles[label], group.count > 1, let index = group.firstIndex(of: window) {
        label += " (\(index + 1))"
      }
      let item = menu.addItem(
        withTitle: label, action: #selector(chooseWindow(_:)), keyEquivalent: "")
      item.target = self
      item.representedObject = window
      if window.isMiniaturized {
        item.image = NSImage(
          systemSymbolName: "minus.rectangle", accessibilityDescription: L("Minimized"))
      } else if window.isKeyWindow {
        item.state = .on
      }
    }
    return menu
  }

  @objc private func chooseWindow(_ item: NSMenuItem) {
    guard let window = item.representedObject as? NSWindow, order.items.contains(window) else {
      return
    }
    restore(window)
  }

  private func restore(_ window: NSWindow) {
    if window.isMiniaturized { window.deminiaturize(nil) }
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    window.attachedSheet?.makeKeyAndOrderFront(nil)
    order.focus(window)
  }

  private func updateDockPresence() {
    let policy: NSApplication.ActivationPolicy = order.needsDockIcon ? .regular : .accessory
    if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
  }
}
