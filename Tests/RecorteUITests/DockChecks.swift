#if DEBUG
  import SwiftUI
  @testable import RecorteApp

  /// AppKit may expose a visible window before the Dock has finished restoring it.
  /// Observe completion before requesting the inverse operation on that window.
  @MainActor
  private final class DockTransitions: NSObject {
    private(set) var minimized = 0
    private(set) var restored = 0

    init(_ window: NSWindow) {
      super.init()
      let center = NotificationCenter.default
      center.addObserver(
        self, selector: #selector(didMinimize),
        name: NSWindow.didMiniaturizeNotification, object: window)
      center.addObserver(
        self, selector: #selector(didRestore),
        name: NSWindow.didDeminiaturizeNotification, object: window)
    }

    @objc private func didMinimize(_ note: Notification) { minimized += 1 }
    @objc private func didRestore(_ note: Notification) { restored += 1 }
    deinit { NotificationCenter.default.removeObserver(self) }
  }

  /// Exercise real AppKit windows in the test bundle. No other application is controlled.
  @MainActor
  func verifyDock(_ controller: AppController) async {
    let windows = controller.windows.openWindows
    let documents = windows.filter { window in
      window is Editor || window.contentView is NSHostingView<MovieEditor>
        || window.contentView is NSHostingView<AIShare>
    }
    precondition(documents.contains { $0 is Editor })
    precondition(documents.contains { $0.contentView is NSHostingView<MovieEditor> })
    precondition(documents.contains { $0.contentView is NSHostingView<AIShare> })
    precondition(documents.contains { ($0 as? Editor)?.state.privacy != nil })
    for window in windows where !documents.contains(window) { window.close() }
    let menu = controller.applicationDockMenu(NSApp)!
    precondition(NSApp.activationPolicy() == .regular && menu.numberOfItems == documents.count)
    for window in documents {
      precondition(window.styleMask.contains(.miniaturizable))
      precondition(menu.items.contains { ($0.representedObject as? NSWindow) === window })
    }
    logQA("Dock menu lists the open editor, Video Editor, AI and editor with privacy properties")
    let editor = documents.first { $0 is Editor && ($0 as? Editor)?.state.privacy == nil }!
    let review = documents.first { ($0 as? Editor)?.state.privacy != nil }!
    let editorEvents = DockTransitions(editor)
    let reviewEvents = DockTransitions(review)
    for window in documents { window.miniaturize(nil) }
    await expectEventually("All open documents can be minimized") {
      documents.allSatisfy(\.isMiniaturized) && editorEvents.minimized == 1
        && reviewEvents.minimized == 1
    }
    precondition(NSApp.activationPolicy() == .regular)
    let minimizedMenu = controller.applicationDockMenu(NSApp)!
    let index = minimizedMenu.items.firstIndex { ($0.representedObject as? NSWindow) === review }!
    minimizedMenu.performActionForItem(at: index)
    await expectEventually("The Dock menu restores the selected review") {
      reviewEvents.restored == 1 && !review.isMiniaturized && review.isVisible
        && editor.isMiniaturized
    }

    for window in documents where window !== editor && window !== review { window.close() }
    precondition(!controller.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true))
    await expectEventually("Reopening prioritizes a minimized editor over the visible review") {
      editorEvents.restored == 1 && !editor.isMiniaturized && editor.isVisible
    }
    review.close()
    await expectEventually("Only the restored editor remains in the Dock menu") {
      let menu = controller.applicationDockMenu(NSApp)
      return NSApp.activationPolicy() == .regular && menu?.numberOfItems == 1
        && (menu?.items.first?.representedObject as? NSWindow) === editor
        && editor.standardWindowButton(.miniaturizeButton)?.isEnabled == true
    }
    editor.miniaturize(nil)
    await expectEventually("The only minimized window keeps the Dock icon") {
      editorEvents.minimized == 2 && editor.isMiniaturized && NSApp.activationPolicy() == .regular
    }
    precondition(!controller.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false))
    await expectEventually("Reopening with no visible windows restores the editor") {
      editorEvents.restored == 2 && !editor.isMiniaturized && editor.isVisible
    }
    editor.close()
    await expectEventually("Closing the last window restores menu bar mode") {
      NSApp.activationPolicy() == .accessory && controller.applicationDockMenu(NSApp) == nil
    }
    logQA("Dock remains while minimized, restores the chosen window and leaves on last close")
  }

  @MainActor
  func expectEventually(_ message: String, log: Bool = true, _ condition: () -> Bool) async {
    // Give AppKit time to finish each animation, including on a busy machine.
    for _ in 0..<60 {
      try? await Task.sleep(for: .milliseconds(100))
      if condition() {
        if log { logQA(message) }
        return
      }
    }
    checkUI(false, message)
  }
#endif
