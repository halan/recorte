import AppKit
import MacAdapters

extension AppController {
  func applicationDidFinishLaunching(_ notification: Notification) {
    DraggedPNG.clean()
    FileCaptureStore().clean()
    Editor.migrateEditorDefaults(.standard)
    item.button?.image = NSImage(
      systemSymbolName: "viewfinder", accessibilityDescription: "Recorte")
    item.button?.toolTip = "Recorte"
    UserDefaults.standard.register(defaults: [
      "captureSnap": true, "rulerSnap": true, "scrollSnap": true, "scanPreview": true, "guides": true,
      "magnifier": false, "sound": true, "captureFlash": true,
      "preview": true, "closeAfterDrag": true,
      "history": true, "region": true,
      "clicks": true, "display": 1,
      "historyCapacity": 20, "quality": 0.9, "previewScale": 1.0, "activeScreen": true,
    ])
    ShortcutCenter.shared.start(self)
    item.menu = statusMenu()
    let main = NSMenu()
    let appEntry = main.addItem(withTitle: "Recorte", action: nil, keyEquivalent: "")
    let appMenu = NSMenu()
    let about = appMenu.addItem(
      withTitle: L("About Recorte"), action: #selector(aboutApp), keyEquivalent: "")
    about.target = self
    appMenu.addItem(.separator())
    let prefs = appMenu.addItem(
      withTitle: L("Preferences…"), action: #selector(openPrefs), keyEquivalent: ",")
    prefs.target = self
    appMenu.addItem(.separator())
    appMenu.addItem(
      withTitle: L("Hide Recorte"), action: #selector(NSApplication.hide(_:)),
      keyEquivalent: "h")
    appMenu.addItem(
      withTitle: L("Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)),
      keyEquivalent: "h"
    ).keyEquivalentModifierMask = [.command, .option]
    appMenu.addItem(
      withTitle: L("Show All"), action: #selector(NSApplication.unhideAllApplications(_:)),
      keyEquivalent: "")
    appMenu.addItem(.separator())
    appMenu.addItem(
      withTitle: L("Quit Recorte"), action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    appEntry.submenu = appMenu
    let edit = main.addItem(withTitle: L("Edit"), action: nil, keyEquivalent: "")
    let editMenu = NSMenu(title: L("Edit"))
    for (title, action, key) in [
      (L("Undo"), "undo:", "z"), (L("Redo"), "redo:", "Z"), (L("Cut"), "cut:", "x"),
      (L("Copy"), "copy:", "c"),
      (L("Paste"), "paste:", "v"), (L("Select All"), "selectAll:", "a"),
    ] {
      editMenu.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
    }
    edit.submenu = editMenu
    let view = main.addItem(withTitle: L("View"), action: nil, keyEquivalent: "")
    let viewMenu = NSMenu(title: L("View"))
    let prev = viewMenu.addItem(
      withTitle: L("Capture Previous Area"), action: #selector(start), keyEquivalent: "")
    prev.target = self
    prev.tag = AppCommand.previous.rawValue
    let hist = viewMenu.addItem(
      withTitle: L("Collection"), action: #selector(start), keyEquivalent: "")
    hist.target = self
    hist.tag = AppCommand.history.rawValue
    view.submenu = viewMenu
    let window = main.addItem(withTitle: L("Window"), action: nil, keyEquivalent: "")
    let sub = NSMenu(title: L("Window"))
    sub.addItem(
      withTitle: L("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)),
      keyEquivalent: "m")
    sub.addItem(
      withTitle: L("Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
    window.submenu = sub
    let help = main.addItem(withTitle: L("Help"), action: nil, keyEquivalent: "")
    let hm = NSMenu(title: L("Help"))
    let tour = hm.addItem(withTitle: L("Show tips again"), action: #selector(start), keyEquivalent: "")
    tour.tag = AppCommand.tour.rawValue
    tour.target = self
    help.submenu = hm
    NSApp.mainMenu = main
  }

  func statusMenu() -> NSMenu {
    let menu = NSMenu(title: "Recorte")
    let commands = Dictionary(
      uniqueKeysWithValues: (groups.flatMap { $0 } + areaActions + overlayActions).map {
        ($0.id, $0)
      })
    func append(_ id: AppCommand, to parent: NSMenu, title: String? = nil, icon: String? = nil) {
      guard let cmd = commands[id] else {
        preconditionFailure("Missing menu command \(id)")
      }
      let e = parent.addItem(
        withTitle: title ?? cmd.title, action: #selector(start), keyEquivalent: "")
      e.target = self
      e.tag = cmd.id.rawValue
      let symbol = icon ?? cmd.icon
      if !symbol.isEmpty {
        e.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      }
      if let key = ShortcutCenter.shared.assigned[cmd.id], shortcuts.contains(cmd.id) {
        e.keyEquivalent = key.symbol.lowercased()
        e.keyEquivalentModifierMask = key.modifiers
      }
      if cmd.id == .quit { e.keyEquivalent = "q" }
      if cmd.id == .preferences { e.keyEquivalent = "," }
    }
    func section(_ ids: [AppCommand], in parent: NSMenu) {
      if !parent.items.isEmpty { parent.addItem(.separator()) }
      for id in ids { append(id, to: parent) }
    }
    func submenu(_ title: String, icon: String, sections: [[AppCommand]]) {
      let entry = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
      entry.tag = -1
      entry.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
      let child = NSMenu(title: title)
      for ids in sections { section(ids, in: child) }
      entry.submenu = child
    }

    section([.allInOne, .area, .window, .fullscreen, .scrolling, .record], in: menu)
    submenu(
      L("More Capture Options"), icon: "ellipsis.circle",
      sections: [
        [.previous, .allDisplays, .timer],
        [.privateArea, .annotateArea, .copyArea, .copyFullscreen, .saveArea, .pinArea],
        [.livePin, .workflow], [.desktopIcons],
      ])
    menu.addItem(.separator())
    submenu(L("Screenshot Editor"), icon: "photo", sections: [[.open, .clipboard, .batch]])
    append(.videoStudio, to: menu, icon: "film")
    append(.history, to: menu, title: L("Collection"), icon: "rectangle.stack")
    section([.text, .ruler], in: menu)
    submenu(
      L("Previews & Pins"), icon: PreviewStack.symbol,
      sections: [
        [.undoDismissal, .restorePreviews, .restoreLast, .pinLast, .pinFile, .togglePins],
        [.saveOverlays, .dismissOverlays],
      ])
    menu.addItem(.separator())
    append(.tour, to: menu)
    append(.preferences, to: menu, title: L("Preferences…"), icon: "gearshape")
    append(.about, to: menu, title: L("About Recorte"), icon: "info.circle")
    append(.quit, to: menu, title: L("Quit Recorte"), icon: "power")
    menu.commandItem(.undoDismissal)?.isHidden = true
    menu.commandItem(.restorePreviews)?.isHidden = true
    menu.delegate = self
    refreshTimerItem(in: menu)
    return menu
  }

  func refreshTimerItem(in menu: NSMenu? = nil) {
    let timer = CaptureTimer()
    let entry = (menu ?? item.menu)?.commandItem(.timer)
    entry?.title = L("Self-Timer") + " · " + String(timer.seconds) + " s"
    entry?.state = timer.enabled ? .on : .off
  }

  @objc func aboutApp() {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(nil)
  }
  @objc func openPrefs() { perform(.preferences) }
  @objc func start(_ sender: NSMenuItem) {
    guard let command = AppCommand(rawValue: sender.tag) else { return }
    perform(command)
  }
}

extension AppController: NSMenuDelegate {
  func menuNeedsUpdate(_ menu: NSMenu) {
    refreshTimerItem(in: menu)
    refreshAccessHint(in: menu)
    menu.commandItem(.undoDismissal)?.isHidden = dismissedPreview == nil
    menu.commandItem(.restorePreviews)?.isHidden = !previews.contains(where: \.hiddenByUser)
  }
}

extension NSMenu {
  func commandItem(_ command: AppCommand) -> NSMenuItem? {
    for item in items {
      if item.action == #selector(AppController.start(_:)), item.tag == command.rawValue {
        return item
      }
      if let match = item.submenu?.commandItem(command) { return match }
    }
    return nil
  }
}
