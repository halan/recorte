#if DEBUG
  import AppKit

  @MainActor
  // Render only the test app's own windows, without capturing the desktop.
  func documentWindow(_ window: NSWindow, _ name: String) {
    if !window.isVisible { window.makeKeyAndOrderFront(nil) }
    window.display()
    guard let root = window.contentView?.superview,
      let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds)
    else { return }
    root.cacheDisplay(in: root.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(name + ".png"))
  }
#endif
