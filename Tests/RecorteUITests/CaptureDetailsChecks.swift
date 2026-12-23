#if DEBUG
  import AppKit
  import SwiftUI
  @testable import RecorteApp

  @MainActor private func detailControl(_ window: NSWindow, named label: String) -> NSView? {
    func find(_ view: NSView) -> NSView? {
      guard !view.isHiddenOrHasHiddenAncestor else { return nil }
      if let marker = view as? DetailTarget.Marker, marker.label == label,
        !view.bounds.intersection(view.visibleRect).isEmpty
      {
        return marker
      }
      for child in view.subviews {
        if let result = find(child) { return result }
      }
      return nil
    }
    guard let content = window.contentView else { return nil }
    return find(content.superview ?? content)
  }

  @MainActor private func clickDetail(_ view: NSView?) {
    guard let view, let window = view.window else { checkUI(false, "Missing details control"); return }
    let rect = view.convert(view.bounds.intersection(view.visibleRect), to: nil)
    // Target the actual popover window. Posting a down event through the app
    // can send it through the outside-click monitor of a transient popover.
    func event(_ kind: NSEvent.EventType) -> NSEvent {
      NSEvent.mouseEvent(
        with: kind, location: CGPoint(x: rect.midX, y: rect.midY),
        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1,
        pressure: kind == .leftMouseUp ? 0 : 1)!
    }
    window.sendEvent(event(.mouseMoved))
    let down = event(.leftMouseDown)
    NSApp.postEvent(event(.leftMouseUp), atStart: true)
    window.sendEvent(down)
  }

  @MainActor func verifyCaptureDetails() async {
    DetailTarget.enabled = true
    defer { DetailTarget.enabled = false }
    let controller = AppController(privacyRules: PrivacyRuleBook())
    let defaults = UserDefaults.standard
    let old = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    var options = old
    options["history"] = true
    options["storeNothing"] = false
    options["omitMetadata"] = false
    options["omitText"] = false
    options["saveBrowserAddress"] = true
    defaults.setVolatileDomain(options, forName: UserDefaults.argumentDomain)
    defer { defaults.setVolatileDomain(old, forName: UserDefaults.argumentDomain) }
    let library = controller.library
    let image = markerSample()
    let data = image.cgImage(forProposedRect: nil, context: nil, hints: nil)!.pngData()!
    library.add(
      data, image: image,
      origin: CaptureDetails(
        application: "Notes",
        address: "https://example.org/" + String(repeating: "sample/", count: 40)))
    let id = library.identify(image)!
    defer { library.remove(id) }
    await expectEventually("Details fixture has OCR") {
      library.index[id]?.text?.localizedCaseInsensitiveContains("cotton") == true
    }
    for editor in [false, true] {
      let owner: NSWindow =
        editor
        ? Editor(image, router: controller)
        : host(
          Gallery(library: library, edit: { _ in }, overlay: { _ in }, pin: { _ in }),
          L("Collection"))
      NSApp.activate(ignoringOtherApps: true)
      owner.center()
      owner.makeKeyAndOrderFront(nil)
      defer { owner.close() }
      let source = editor ? "Editor" : "Collection"
      await expectEventually(source + " exposes capture details") {
        detailControl(owner, named: L("Capture details")) != nil
      }
      await expectEventually(source + " receives pointer events") { owner.isKeyWindow }
      let existing = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
      clickDetail(detailControl(owner, named: L("Capture details")))
      func popover() -> NSWindow? {
        NSApp.windows.first {
          $0.isVisible && !existing.contains(ObjectIdentifier($0))
            && detailControl($0, named: L("Recognized text")) != nil
        }
      }
      await expectEventually(source + " opens details") { popover() != nil }
      let window = popover()!
      window.appearance = NSAppearance(named: .aqua)
      // Render only the hosted content. The translucent window frame needs a real desktop.
      func documentPanel(_ name: String) {
        guard !editor, let view = window.contentView,
          let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let context = NSGraphicsContext.current!.cgContext
        context.setBlendMode(.destinationOver)
        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: rep.pixelsWide, height: rep.pixelsHigh))
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(
          to: dir.appendingPathComponent(name + ".png"))
      }
      try? await Task.sleep(for: .milliseconds(350))
      documentPanel("capture-details")
      let initial = window.frame.size
      let action = detailControl(window, named: L("Recognized text"))!
      clickDetail(action)
      let text = library.index[id]!.text!
      await expectEventually(source + " shows OCR in a stable popover") {
        window.isVisible && window.frame.size == initial && detailControl(window, named: text) != nil
      }
      try? await Task.sleep(for: .milliseconds(450))
      checkUI(
        window.isVisible && window.frame.size == initial,
        "OCR popover visible=\(window.isVisible) active=\(NSApp.isActive) size=\(window.frame.size) expected=\(initial)"
      )
      documentPanel("recognized-text")
      func press(_ label: String, showing next: String) async {
        await expectEventually(label, log: false) { detailControl(window, named: label) != nil }
        clickDetail(detailControl(window, named: label))
        await expectEventually(source + " keeps the popover open after " + label) {
          window.isVisible && window.frame.size == initial && detailControl(window, named: next) != nil
        }
      }
      await press(L("Back"), showing: L("Full browser URL"))
      checkUI(detailControl(window, named: text) == nil)
      await press(L("Full browser URL"), showing: library.index[id]!.address!)
      await press(L("Back"), showing: L("Recognized text"))
      await press(L("Recognized text"), showing: text)
      if editor {
        options["omitText"] = true
        defaults.setVolatileDomain(options, forName: UserDefaults.argumentDomain)
        library.applyPolicy()
        await expectEventually("Revocation clears visible text without resizing") {
          window.isVisible && window.frame.size == initial
            && detailControl(window, named: text) == nil
            && detailControl(window, named: L("Full browser URL")) != nil
        }
      }
      window.orderOut(nil)
    }
  }
#endif
