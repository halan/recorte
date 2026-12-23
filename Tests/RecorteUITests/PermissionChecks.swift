#if DEBUG
  import AppKit
  import Security
  @testable import RecorteApp

  /// Compose only the test card and the arrow at its highest point.
  @MainActor func documentPermission(
    _ panel: NSPanel, arrow: PermissionArrow,
    pane: PermissionPane, filename: String? = nil
  ) {
    panel.display()
    let root = panel.contentView!
    guard let image = root.bitmapImageRepForCachingDisplay(in: root.bounds),
      let overlay = arrow.window
    else { checkUI(false, "Missing guide"); return }
    root.cacheDisplay(in: root.bounds, to: image)
    let size = CGSize(
      width: panel.frame.width + (arrow.pointsRight ? 82 : 32),
      height: panel.frame.height + (arrow.pointsRight ? 32 : 66))
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
      pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let origin = CGPoint(x: 16, y: 16)
    image.draw(in: CGRect(origin: origin, size: panel.frame.size))
    let transform = NSAffineTransform()
    transform.translateX(
      by: origin.x + overlay.frame.minX - panel.frame.minX,
      yBy: origin.y + overlay.frame.minY - panel.frame.minY)
    transform.concat()
    arrow.drawArrow(offset: PermissionArrow.height(at: 0.39, reduceMotion: false))
    NSGraphicsContext.restoreGraphicsState()
    let name = filename ?? (pane == .screen ? "permission-screen" : "permission-accessibility")
    try! rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(name + ".png"))
  }

  // Illustrate the guide against a synthetic list only. Use actual AppKit window positions.
  @MainActor private func documentListTarget(_ frame: CGRect, panel: NSPanel, overlay: NSPanel) {
    guard let root = panel.contentView,
      let image = root.bitmapImageRepForCachingDisplay(in: root.bounds)
    else { checkUI(false, "Missing permission card"); return }
    root.cacheDisplay(in: root.bounds, to: image)
    let size = CGSize(width: 584, height: 610)
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
      pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor(white: 0.95, alpha: 1).setFill()
    NSBezierPath(roundedRect: CGRect(origin: .zero, size: size), xRadius: 20, yRadius: 20).fill()
    func label(_ title: String, _ point: CGPoint, _ size: CGFloat, _ weight: NSFont.Weight) {
      (title as NSString).draw(
        at: point,
        withAttributes: [
          .font: NSFont.systemFont(ofSize: size, weight: weight),
          .foregroundColor: NSColor(white: 0.16, alpha: 1),
        ])
    }
    label("Screen & System Audio Recording", CGPoint(x: 28, y: 569), 18, .semibold)
    let list = CGRect(x: 26, y: 203, width: 532, height: 345)
    func local(_ rect: CGRect) -> CGRect {
      rect.offsetBy(dx: list.maxX + 12 - frame.maxX, dy: list.minY + 447 - frame.maxY)
    }
    NSColor.white.setFill()
    NSBezierPath(roundedRect: list, xRadius: 14, yRadius: 14).fill()
    let rows = [
      "Conference", "Design Studio", "Meeting Room", "Notebook", "Presenter", "Recorder", "Studio",
      "Whiteboard",
    ]
    let icons = [
      "video", "paintbrush", "person.2", "book", "rectangle.on.rectangle", "record.circle", "display",
      "pencil",
    ]
    for (index, name) in rows.enumerated() {
      let y = list.maxY - CGFloat(index * 40) - 20
      let icon = NSImage(systemSymbolName: icons[index], accessibilityDescription: nil)!
      icon.draw(in: CGRect(x: 42, y: y - 9, width: 20, height: 18))
      label(name, CGPoint(x: 76, y: y - 9), 14, .regular)
      NSColor.systemBlue.setFill()
      NSBezierPath(roundedRect: CGRect(x: 505, y: y - 9, width: 34, height: 18), xRadius: 9, yRadius: 9)
        .fill()
      NSColor.white.setFill()
      NSBezierPath(ovalIn: CGRect(x: 522, y: y - 7, width: 14, height: 14)).fill()
      NSColor(white: 0.92, alpha: 1).setFill()
      NSBezierPath(rect: CGRect(x: 76, y: y - 20, width: 462, height: 1)).fill()
    }
    label("+    −", CGPoint(x: 37, y: list.minY + 3), 15, .medium)
    let card = local(panel.frame)
    let snapshot = NSImage(size: panel.frame.size)
    snapshot.addRepresentation(image)
    snapshot.draw(in: card, from: .zero, operation: .sourceOver, fraction: 1)
    let arrow = local(overlay.frame)
    PermissionArrow.draw(
      at: CGPoint(
        x: arrow.midX,
        y: arrow.minY + PermissionArrow.baseInset + PermissionArrow.height(at: 0.39, reduceMotion: false)))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent("permission-placement.png"))
  }

  @MainActor func verifyPermissionReport() async {
    checkUI(
      ScreenAccessProbe.readFreshDecision() != nil,
      "A silent launch of this same test bundle returns an explicit permission status")
    let visible = NSScreen.main!.visibleFrame
    let frame = CGRect(x: visible.midX - 350, y: visible.minY + 190, width: 700, height: 500)
    let standard = CGRect(x: visible.midX - 350, y: visible.maxY - 686, width: 700, height: 686)
    let fallback = PermissionGuide(
      allowed: { _ in false }, launch: { _ in true },
      destination: { (standard, visible) })
    fallback.show([.screen])
    fallback.allow(.screen)
    await expectEventually("Unmeasured Screen Recording list gets a guide below the app rows") {
      guard let panel = fallback.panel, let overlay = fallback.overlay else { return false }
      let bottom = standard.maxY - 447
      return overlay.isVisible && overlay.ignoresMouseEvents && (44...48).contains(bottom - panel.frame.maxY)
        && panel.frame.maxY + PermissionArrow.peakAboveCard + 12 <= bottom && standard.contains(panel.frame)
    }
    if Bundle.main.preferredLocalizations.first == "en" {
      documentListTarget(standard, panel: fallback.panel!, overlay: fallback.overlay!)
    }
    fallback.dismiss()
    // Use a synthetic requirement in the test process only, never touch TCC.
    let defaults = UserDefaults.standard
    let original = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    var older: SecRequirement?
    var bytes: CFData?
    checkUI(
      SecRequirementCreateWithString(
        "identifier \"test.previous.Recorte\"" as CFString,
        [], &older) == errSecSuccess)
    checkUI(SecRequirementCopyData(older!, [], &bytes) == errSecSuccess)
    var code: SecCode?
    var file: SecStaticCode?
    var current: SecRequirement?
    var currentData: CFData?
    checkUI(SecCodeCopySelf([], &code) == errSecSuccess)
    checkUI(SecCodeCopyStaticCode(code!, [], &file) == errSecSuccess)
    checkUI(SecCodeCopyDesignatedRequirement(file!, [], &current) == errSecSuccess)
    checkUI(SecRequirementCopyData(current!, [], &currentData) == errSecSuccess)
    for (requirement, expected): (Data, Int32) in [
      (currentData! as Data, 20), (bytes! as Data, 21),
      (Data([0]), 20),
    ] {
      let child = Process()
      child.executableURL = Bundle.main.executableURL
      child.arguments = ["--check-signing-history", requirement.base64EncodedString()]
      do { try child.run() } catch { checkUI(false, "Could not relaunch QA bundle"); return }
      child.waitUntilExit()
      checkUI(
        child.terminationReason == .exit && child.terminationStatus == expected,
        "Fresh process distinguishes current, incompatible and unreadable signing history")
    }
    logQA("Fresh process verified three signing histories")
    var domain = original
    domain[ScreenGrantHistory.key] = bytes! as Data
    defaults.setVolatileDomain(domain, forName: UserDefaults.argumentDomain)
    checkUI(
      ScreenGrantHistory.deniedHint() == .changed, "The signed process rejects an incompatible prior identity"
    )
    var destinationFrame = standard
    var destinationVisible = visible
    var listed = true
    var scans = 0
    let replaced = PermissionGuide(
      screenListDepth: { _ in 447 },
      screenSample: { _ in
        scans += 1
        return ScreenListSample(rows: listed ? 8 : 7, containsRecorte: listed, depth: listed ? 447 : 407)
      }, screenHint: ScreenGrantHistory.deniedHint,
      pollScreen: {
        await Task.yield(); return false
      }, allowed: { _ in false },
      launch: { _ in true }, destination: { (destinationFrame, destinationVisible) })
    replaced.show([.screen])
    replaced.allow(.screen)
    await expectEventually("Changed signature preserves the first-list target and drag handle") {
      guard let card = replaced.panel, replaced.overlay?.isVisible == true else { return false }
      return replaced.dragSource != nil && abs(card.frame.maxY - (standard.maxY - 493)) < 1
    }
    documentPermission(
      replaced.panel!, arrow: replaced.overlay!.contentView as! PermissionArrow,
      pane: .screen, filename: "permission-signature")
    await expectEventually("Observe the old row before removal") { scans > 0 }
    checkUI(replaced.recovery?.adding == false)
    let handle = replaced.dragSource
    destinationFrame = standard.offsetBy(dx: -40, dy: 0)
    await expectEventually("Guide follows Settings across display coordinates without replacing the handle") {
      replaced.panel?.frame.maxX == destinationFrame.maxX - 12 && replaced.dragSource === handle
    }
    destinationVisible.size.width = destinationFrame.maxX - visible.minX - 72
    await expectEventually("A resolution change alone keeps the guide in the visible work area") {
      guard let panel = replaced.panel else { return false }
      return destinationVisible.contains(panel.frame) && replaced.dragSource === handle
    }
    destinationFrame = standard
    destinationVisible = visible
    await expectEventually("Restore the original display before removing the app") {
      replaced.panel?.frame.maxX == standard.maxX - 12
    }
    listed = false
    await expectEventually("Removing Recorte advances the same card without granting access") {
      replaced.recovery?.adding == true && replaced.report?.pending == .screen
        && replaced.report?.granted.isEmpty == true && replaced.panel?.frame.maxY == standard.maxY - 453
    }
    try? await Task.sleep(for: .milliseconds(350))
    documentPermission(
      replaced.panel!, arrow: replaced.overlay!.contentView as! PermissionArrow,
      pane: .screen, filename: "permission-readd")
    let key = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
      windowNumber: replaced.panel!.windowNumber, context: nil, characters: "\r",
      charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
    for adding in [false, true] {
      checkUI(replaced.panel!.performKeyEquivalent(with: key), "Return activates the step button")
      await expectEventually("Manual recovery works in both directions") {
        replaced.recovery?.adding == adding
      }
    }
    replaced.dismiss()
    defaults.setVolatileDomain(original, forName: UserDefaults.argumentDomain)
    var opened = [URL]()
    var ready = false
    var granted: Set<PermissionPane> = [.screen]
    var measurements = 0
    var suspendPoll = false
    var waiting: CheckedContinuation<Bool, Never>?
    let guide = PermissionGuide(
      screenListDepth: { _ in
        measurements += 1
        return measurements > 1 ? 302 : nil
      },
      pollScreen: {
        if suspendPoll { return await withCheckedContinuation { waiting = $0 } }
        return granted.contains(.screen)
      }, allowed: { granted.contains($0) },
      launch: {
        opened.append($0); return true
      },
      destination: { ready ? (frame, visible) : nil })
    guide.show([.screen, .accessibility])
    guard let summary = guide.summary else { checkUI(false, "Missing permission summary"); return }
    checkUI(summary.isVisible && guide.panel == nil && guide.overlay == nil && opened.isEmpty)
    checkUI(guide.report?.granted == [.screen])
    documentWindow(summary, "permission-report")
    let origin = guide.report?.frame(for: .accessibility)
    checkUI(origin != nil && summary.frame.contains(origin!))
    guide.allow(.accessibility)
    guide.allow(.accessibility)
    await expectEventually("Allow opens the requested pane only once") {
      opened == [PermissionPane.accessibility.url]
    }
    checkUI(guide.overlay == nil && guide.panel == nil)
    documentWindow(summary, "permission-pending")
    ready = true
    await expectEventually("Card reaches Settings before the arrow appears") {
      guide.overlay?.isVisible == true
    }
    guard let panel = guide.panel, let arrow = guide.overlay?.contentView as? PermissionArrow
    else { checkUI(false, "Missing drag guide"); return }
    checkUI(abs(panel.frame.maxX - (frame.maxX - 12)) < 1)
    checkUI(visible.contains(panel.frame) && !arrow.pointsRight)
    checkUI(panel.frame.maxY + PermissionArrow.peakAboveCard + 8 <= frame.minY)
    documentPermission(panel, arrow: arrow, pane: .accessibility, filename: "permission-below")
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      checkUI(arrow.offset == 12)
    } else {
      await expectEventually("Arrow jumps beyond the top edge") { arrow.offset > 25 }
      await expectEventually("Arrow returns toward the app icon") { arrow.offset < 5 }
    }
    panel.cancelOperation(nil)
    checkUI(guide.summary?.isVisible == true && guide.overlay == nil && guide.report?.pending == nil)
    logQA("Report key=\(summary.isKeyWindow) active=\(NSApp.isActive) visible=\(summary.isVisible)")
    await expectEventually("Back restores keyboard focus to the report") { summary.isKeyWindow }
    guide.allow(.accessibility)
    await expectEventually("A second attempt can reopen the card") { guide.panel != nil }
    granted.insert(.accessibility)
    await expectEventually("Grant closes both windows and stops the arrow") {
      guide.summary == nil && guide.panel == nil && guide.overlay == nil
    }
    guide.show([.screen, .accessibility])
    checkUI(guide.report?.granted == [.screen, .accessibility])
    guide.dismiss()
    granted.remove(.accessibility)
    guide.show([.screen, .accessibility])
    checkUI(guide.report?.granted == [.screen])
    guide.dismiss()
    granted.insert(.accessibility)
    granted.remove(.screen)
    ready = false

    // Start from the actual menu command. The settings destination and permission
    // are synthetic, so this test cannot request or capture the user's display.
    func newSession() -> AppController {
      let probe = ScreenAccessProbe(current: { true }, fresh: { granted.contains(.screen) })
      let access = ScreenCapturePermission(preflight: probe.allowed)
      let app = AppController(screenPermission: access, privacyRules: PrivacyRuleBook())
      access.guide = { guide.show($0) }
      app.item.menu = app.statusMenu()
      return app
    }
    func chooseArea(_ app: AppController) {
      let menu = app.item.menu!
      menu.performActionForItem(at: menu.index(of: menu.commandItem(.area)!))
    }
    let app = newSession()
    defer { NSStatusBar.system.removeStatusItem(app.item) }
    granted.insert(.screen)
    chooseArea(app)
    checkUI(app.picker != nil && guide.summary == nil)
    app.picker?.windows.first?.dismiss?()
    granted.remove(.screen)
    chooseArea(app)
    checkUI(
      app.picker == nil && guide.summary?.isVisible == true && guide.panel == nil,
      "Revoking access while Recorte stays open shows the hub before the picker")
    checkUI(guide.report?.openingScreenSettings == true && opened.count == 2)
    documentWindow(guide.summary!, "permission-screen-request")
    await expectEventually("Capture Area shows the hub, then opens Screen Recording without a second click") {
      opened.count == 3 && opened.last == PermissionPane.screen.url
    }
    checkUI(guide.panel == nil && guide.overlay == nil && guide.report?.pending == .screen)
    documentWindow(guide.summary!, "permission-screen-pending")
    ready = true
    await expectEventually("Arrow reaches the first list when the list loads after Settings") {
      guard let panel = guide.panel, let overlay = guide.overlay else { return false }
      let firstListBottom = frame.maxY - 302
      return measurements >= 2 && abs(panel.frame.maxY - (firstListBottom - 46)) < 1
        && overlay.frame.maxY <= firstListBottom && frame.contains(panel.frame)
    }
    guard let source = guide.dragSource else { checkUI(false, "No app drag handle"); return }
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let writer = AppDragHandle.draggingItem().item as! NSPasteboardWriting
    checkUI(board.writeObjects([writer]))
    let files =
      board.readObjects(
        forClasses: [NSURL.self],
        options: [.urlReadingFileURLsOnly: true]) as? [URL]
    let expected = Bundle.main.bundleURL.resolvingSymlinksInPath()
    checkUI(files?.count == 1 && files?.first?.resolvingSymlinksInPath() == expected)
    checkUI(expected.pathExtension == "app" && board.pasteboardItems?.count == 1)
    checkUI(board.string(forType: .fileURL).flatMap(URL.init(string:))?.resolvingSymlinksInPath() == expected)
    logQA("The drag transfers exactly one file URL for the running app")
    let center = NSPoint(x: source.bounds.midX, y: source.bounds.midY)
    let location = source.convert(center, to: nil)
    let down = NSEvent.mouseEvent(
      with: .leftMouseDown, location: location, modifierFlags: [],
      timestamp: 0, windowNumber: guide.panel!.windowNumber, context: nil,
      eventNumber: 1, clickCount: 1, pressure: 1)!
    suspendPoll = true
    await expectEventually("A background grant check is in progress") { waiting != nil }
    source.mouseDown(with: down)
    suspendPoll = false
    waiting?.resume(returning: true)
    waiting = nil
    ready = false
    try? await Task.sleep(for: .milliseconds(450))
    checkUI(
      guide.dragSource === source && source.window === guide.panel && guide.panel?.isVisible == true,
      "Keep the drag source in place from mouse-down until release")
    ready = true
    let up = NSEvent.mouseEvent(
      with: .leftMouseUp, location: location, modifierFlags: [],
      timestamp: 0.5, windowNumber: guide.panel!.windowNumber, context: nil,
      eventNumber: 2, clickCount: 1, pressure: 0)!
    source.mouseUp(with: up)
    try? await Task.sleep(for: .milliseconds(300))
    checkUI(
      guide.report?.pending == .screen && guide.panel != nil && app.picker == nil,
      "Completing a drop must not be mistaken for a grant")
    granted.insert(.screen)
    await expectEventually("Only an actual grant dismisses the report after a drop") {
      guide.summary == nil && guide.panel == nil && guide.overlay == nil
    }
    checkUI(app.picker == nil && opened.count == 3)
    let reopened = newSession()
    defer { NSStatusBar.system.removeStatusItem(reopened.item) }
    chooseArea(reopened)
    // Cancel synchronously before any screen sampling can run.
    checkUI(
      reopened.picker != nil && guide.summary == nil && opened.count == 3,
      "A fresh session starts the area picker from the menu after permission is granted")
    reopened.picker?.windows.first?.dismiss?()
    checkUI(reopened.picker == nil)
    logQA("Menu opens area selection after a simulated relaunch with access")
    guide.show([.screen, .camera, .microphone])
    documentWindow(guide.summary!, "permission-recording")
    guide.summary?.cancelOperation(nil)
    checkUI(guide.summary == nil && opened.count == 3)

    var confirmed = false
    var launches = 0
    let early = PermissionGuide(
      automaticDelay: { .milliseconds(200) },
      allowed: { _ in confirmed },
      launch: { _ in
        launches += 1; return true
      },
      destination: { (frame, visible) })
    early.show([.screen])
    early.summary?.cancelOperation(nil)
    try? await Task.sleep(for: .milliseconds(350))
    checkUI(launches == 0 && early.summary == nil, "Closing cancels automatic opening")
    early.show([.screen])
    let other = NSPanel(contentRect: frame, styleMask: .titled, backing: .buffered, defer: false)
    other.makeKeyAndOrderFront(nil)
    checkUI(other.isKeyWindow && early.summary?.isKeyWindow == false)
    early.summary?.makeKeyAndOrderFront(nil)
    other.orderOut(nil)
    try? await Task.sleep(for: .milliseconds(350))
    checkUI(
      launches == 0 && early.report?.openingScreenSettings == false,
      "Losing focus cancels automatic opening even if focus returns")
    early.show([.screen])
    early.show([.accessibility])
    try? await Task.sleep(for: .milliseconds(350))
    checkUI(
      launches == 0 && early.report?.panes == [.accessibility],
      "Closing or replacing the hub cancels its automatic opening")
    early.show([.screen])
    early.allow(.screen)
    early.allow(.screen)
    await expectEventually("Allow advances immediately and can never open Settings twice") {
      launches == 1 && early.overlay != nil
    }
    early.panel?.cancelOperation(nil)
    try? await Task.sleep(for: .milliseconds(350))
    checkUI(
      launches == 1 && early.summary?.isVisible == true && early.panel == nil
        && early.report?.openingScreenSettings == false, "Back must not reopen Settings")
    confirmed = true
    early.allow(.screen)
    checkUI(early.summary == nil && launches == 1, "A late grant closes the stale report")
    confirmed = false
    let manual = PermissionGuide(
      automaticDelay: { nil }, allowed: { _ in false },
      launch: { _ in
        launches += 1; return false
      })
    manual.show([.screen])
    checkUI(manual.report?.openingScreenSettings == false && launches == 1)
    manual.allow(.screen)
    await expectEventually("A failed launch restores the manual action") {
      launches == 2 && manual.report?.pending == nil && manual.panel == nil
    }
    manual.dismiss()
  }
#endif
