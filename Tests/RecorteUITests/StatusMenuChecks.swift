#if DEBUG
  import SwiftUI
  @testable import RecorteApp

  @MainActor
  func verifyStatusMenu(_ controller: AppController) {
    guard let menu = controller.item.menu else {
      checkUI(false, "Missing status menu")
      return
    }
    let catalog = groups.flatMap { $0 } + areaActions + overlayActions
    var seen = Set<AppCommand>()
    func inspect(_ level: NSMenu) {
      var separator = true
      for item in level.items {
        if item.isSeparatorItem {
          checkUI(!separator)
          separator = true
          continue
        }
        separator = false
        checkUI(!item.title.isEmpty && item.image != nil, "Missing title or icon for \(item.title)")
        if let child = item.submenu {
          checkUI(level === menu && child.title == item.title)
          if item.title == L("Previews & Pins") {
            let symbol = NSImage(systemSymbolName: PreviewStack.symbol, accessibilityDescription: nil)
            checkUI(item.image?.tiffRepresentation == symbol?.tiffRepresentation)
          }
          inspect(child)
        } else {
          guard let command = AppCommand(rawValue: item.tag) else {
            checkUI(false, "Unknown command \(item.title)")
            return
          }
          checkUI(item.target === controller && item.action == #selector(AppController.start(_:)))
          checkUI(seen.insert(command).inserted && menu.commandItem(command) === item)
          if let shortcut = ShortcutCenter.shared.assigned[command],
            controller.shortcuts.contains(command)
          {
            checkUI(item.keyEquivalent == shortcut.symbol.lowercased())
            checkUI(item.keyEquivalentModifierMask == shortcut.modifiers)
          }
        }
      }
      checkUI(!separator)
    }
    inspect(menu)
    let original = CaptureTimer()
    let windowCount = controller.windows.openWindows.count
    controller.perform(.timer)
    checkUI(CaptureTimer().enabled != original.enabled)
    checkUI(menu.commandItem(.timer)?.state == (original.enabled ? .off : .on))
    checkUI(controller.windows.openWindows.count == windowCount && controller.picker == nil)
    controller.perform(.timer)
    checkUI(CaptureTimer().enabled == original.enabled)
    checkUI(seen == Set(catalog.map(\.id)))
    checkUI(menu.items.filter { !$0.isSeparatorItem }.count == 17)
    let sections = menu.items.split(whereSeparator: { $0.isSeparatorItem })
    checkUI(sections.count == 4)
    checkUI(sections[1].map(\.title) == [L("Screenshot Editor"), L("Video Editor…"), L("Collection")])
    checkUI(sections[2].prefix(2).map(\.tag) == [AppCommand.text.rawValue, AppCommand.ruler.rawValue])
    checkUI(menu.commandItem(.videoStudio)?.title == L("Video Editor…"))
    for id in [AppCommand.area, .record, .ruler, .text, .history, .tour, .preferences, .quit] {
      checkUI(menu.commandItem(id)?.menu === menu)
    }
    checkUI(menu.commandItem(.desktopIcons)?.menu?.title == L("More Capture Options"))
    checkUI(menu.commandItem(.clipboard)?.menu?.title == L("Screenshot Editor"))
    checkUI(menu.commandItem(.togglePins)?.menu?.title == L("Previews & Pins"))
    logQA("Status menu: \(seen.count) commands, 17 top-level entries, shortcuts and icons verified")
  }

  @MainActor
  func verifyGuidedTour(_ controller: AppController) async {
    let tour = GuidedTour.shared
    let window = host(Scanned(value: "Sample text"), "OCR")
    defer {
      tour.dismiss()
      tour.enabled = false
    }
    tour.enabled = true
    controller.perform(.tour)
    controller.presentWindow(window)
    await expectEventually("OCR tips should open on first use") {
      tour.owner === window && tour.current == .review
    }
    checkUI(window.childWindows?.count == 2)
    tour.act(.next)
    checkUI(tour.current == .lines)
    window.childWindows?.forEach { $0.displayIfNeeded() }
    // Composite only the synthetic OCR window and its two child panels.
    let panels = window.childWindows ?? []
    func targets(_ node: NSView) -> [CGRect] {
      if let marker = node as? GuideAnchor, let target = marker.target {
        checkUI(
          marker.bounds.contains(CGRect(origin: .zero, size: target.size)),
          "A spotlight cannot exceed the control it points to")
        return [target]
      }
      return node.subviews.flatMap(targets)
    }
    let controls = targets(window.contentView!)
    checkUI(controls.count == 2 && !controls[0].intersects(controls[1]))
    guard let toggle = controls.min(by: { $0.height < $1.height }),
      let card = panels.first(where: { !$0.ignoresMouseEvents })
    else {
      checkUI(false, "Missing OCR toggle or tip card")
      return
    }
    checkUI(
      card.frame.minY > toggle.maxY && card.frame.minX < toggle.midX && card.frame.maxX > toggle.midX,
      "The second OCR tip should point down at the line-break toggle")
    let bounds = panels.reduce(window.frame) { $0.union($1.frame) }
    let image = NSImage(size: bounds.size)
    image.lockFocus()
    for layer in [window] + panels.sorted(by: { $0.ignoresMouseEvents && !$1.ignoresMouseEvents }) {
      guard let view = layer.contentView?.superview,
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
      else { continue }
      view.cacheDisplay(in: view.bounds, to: rep)
      let destination = layer.frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
      rep.draw(
        in: destination, from: .zero, operation: .sourceOver, fraction: 1,
        respectFlipped: true, hints: nil)
    }
    image.unlockFocus()
    if let png = image.cgImage(forProposedRect: nil, context: nil, hints: nil)?.pngData(scale: 2) {
      try! png.write(to: dir.appendingPathComponent("guided-tour.png"))
    }
    tour.act(.back)
    checkUI(tour.current == .review)
    tour.act(.skip)
    checkUI((window.childWindows ?? []).isEmpty)
    tour.present(in: window)
    checkUI(tour.current == nil)
    controller.perform(.tour)
    await expectEventually("A reset replays tips in the current window") { tour.current == .review }
    window.close()
    checkUI(tour.owner == nil && tour.current == nil)
    logQA("First-use tips anchored to OCR controls, skipped, replayed and removed on close")
    var commands: [AppCommand] = []
    let strip = CaptureStrip { commands.append($0) }
    let tools = controller.presentWindow(host(strip.padding(80), "Capture Tools"))
    defer { tools.close() }
    await expectEventually("Capture Tools starts its own guide") {
      tour.owner === tools && tour.current == .mode
    }
    let buttons = targets(tools.contentView!)
    checkUI(buttons.count == 7)
    for step in GuideFeature.tools.steps {
      checkUI(tour.current == step)
      tour.act(.next)
    }
    checkUI(tour.current == nil && commands.isEmpty)
    logQA("All seven toolbar tips completed without triggering a capture")
  }
#endif
