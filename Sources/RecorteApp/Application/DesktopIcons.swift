import SwiftUI

extension AppController {
  func toggleDesktop() {
    if desktop.isEmpty {
      for screen in NSScreen.screens {
        let w = NSWindow(
          contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        if let url = NSWorkspace.shared.desktopImageURL(for: screen),
          let image = NSImage(contentsOf: url)
        {
          let v = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
          v.wantsLayer = true
          v.layer?.contents = image
          v.layer?.contentsGravity = .resizeAspectFill
          v.layer?.masksToBounds = true
          w.contentView = v
        } else {
          w.backgroundColor = .underPageBackgroundColor
        }
        desktop.append(w)
        w.orderFrontRegardless()
      }
    } else {
      desktop.forEach { $0.close() }
      desktop.removeAll()
    }
    item.menu?.commandItem(.desktopIcons)?.title =
      desktop.isEmpty ? L("Hide Desktop Icons") : L("Show Desktop Icons")
  }
}
