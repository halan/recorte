#if DEBUG
  import AppKit
  import ImageEditing
  import MacAdapters
  import SwiftUI
  @testable import RecorteApp

  @MainActor
  private func maskSample() -> NSImage {
    let image = NSImage(size: CGSize(width: 812, height: 414))
    image.lockFocus()
    defer { image.unlockFocus() }
    NSColor.white.setFill()
    CGRect(origin: .zero, size: image.size).fill()
    let dark = NSColor(srgbRed: 0.1, green: 0.14, blue: 0.24, alpha: 1)
    let accent = NSColor(srgbRed: 0.2, green: 0.35, blue: 0.78, alpha: 1)
    func label(_ string: String, x: Int, y: Int, font: NSFont, color: NSColor) {
      (string as NSString).draw(
        at: CGPoint(x: x, y: y), withAttributes: [.font: font, .foregroundColor: color])
    }
    label("Project access", x: 42, y: 332, font: .boldSystemFont(ofSize: 34), color: dark)
    accent.setFill()
    NSBezierPath(ovalIn: CGRect(x: 44, y: 203, width: 72, height: 72)).fill()
    label("Owner", x: 150, y: 252, font: .boldSystemFont(ofSize: 16), color: accent)
    label("alex@example.org", x: 150, y: 207, font: .systemFont(ofSize: 27), color: dark)
    NSColor(white: 0.88, alpha: 1).setFill()
    CGRect(x: 44, y: 170, width: 706, height: 1).fill()
    label("Send reports to", x: 150, y: 120, font: .boldSystemFont(ofSize: 16), color: accent)
    label("alex@example.org", x: 150, y: 75, font: .systemFont(ofSize: 27), color: dark)
    let card = CGRect(x: 550, y: 212, width: 174, height: 58)
    dark.setFill()
    NSBezierPath(roundedRect: card, xRadius: 11, yRadius: 11).fill()
    label("Manage access", x: 574, y: 230, font: .boldSystemFont(ofSize: 17), color: .white)
    return image
  }

  @MainActor
  func verifyEditorMasks(_ controller: AppController) async {
    do { try verifyVisionEmail() } catch {
      logQA("Vision error in app: \(error)")
      checkUI(false, "OCR failed")
      return
    }
    let defaults = UserDefaults.standard
    let previous = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    var settings = previous
    settings["scanPreview"] = true
    defaults.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
    controller.show(maskSample())
    defaults.setVolatileDomain(previous, forName: UserDefaults.argumentDomain)
    let editor = controller.windows.openWindows.last as! Editor
    defer { editor.close() }
    let c = editor.canvas
    let privateBoard = NSPasteboard.withUniqueName()
    defer { privateBoard.releaseGlobally() }
    editor.setFrame(
      CGRect(origin: editor.frame.origin, size: CGSize(width: editor.minSize.width, height: 610)),
      display: true)
    editor.choose(.arrow)
    await expectEventually("Direct editor detection finds both visible addresses") {
      editor.state.privacyIndicator == .detected(2)
    }
    try? await Task.sleep(for: .milliseconds(200))
    documentWindow(editor, "privacy-indicator")
    editor.choose(.blackout)
    await expectEventually("Editor mask targets ready") { c.masks.text != nil && !c.masks.loading }
    let original = c.png()!
    func point(_ p: CGPoint) -> CGPoint {
      c.convert(CGPoint(x: c.area.minX + p.x * c.zoom, y: c.area.minY + p.y * c.zoom), to: nil)
    }
    func event(_ type: NSEvent.EventType, _ p: CGPoint, _ flags: NSEvent.ModifierFlags = [])
      -> NSEvent
    {
      NSEvent.mouseEvent(
        with: type, location: point(p), modifierFlags: flags, timestamp: 0,
        windowNumber: editor.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    func gesture(_ a: CGPoint, _ b: CGPoint? = nil, _ flags: NSEvent.ModifierFlags = []) {
      c.mouseDown(with: event(.leftMouseDown, a, flags))
      if let b { c.mouseDragged(with: event(.leftMouseDragged, b, flags)) }
      c.mouseUp(with: event(.leftMouseUp, b ?? a, flags))
    }
    func snapshot(_ name: String) async {
      try? await Task.sleep(for: .milliseconds(180))
      documentWindow(editor, name)
    }

    let first = CGPoint(x: 203, y: 222)
    let other = CGPoint(x: 241, y: 90)
    let hover = event(.mouseMoved, first)
    c.mouseMoved(with: hover)
    if c.masks.target == nil {
      logQA(
        "Mask probe: tool \(c.tool), snap \(c.masks.snap), point \(c.point(hover)), OCR hit \(c.masks.text?.hit(at: first) != nil)"
      )
      documentWindow(editor, "mask-missing-target")
    }
    logQA(
      "Mask hover: \(String(describing: c.masks.target?.box)), matches \(c.masks.target?.matches.count ?? 0)"
    )
    checkUI(c.masks.target?.sensitive == true && c.masks.target?.matches.count == 1)
    checkUI(c.masks.target!.box.contains(CGPoint(x: 363, y: 222)))
    checkUI(c.png() == original)
    await snapshot("mask-hover")
    let visibleItems = editor.toolbar?.visibleItems ?? []
    let save = visibleItems.first { $0.itemIdentifier.rawValue == "save" }?.view
    logQA(
      "Toolbar at \(editor.frame.width) pt: \(visibleItems.count) visible, save \(save?.frame.width ?? 0) pt"
    )
    checkUI(visibleItems.count == 3 && (save?.frame.width ?? 0) >= 60, "Missing Save action")
    c.mouseMoved(with: event(.mouseMoved, first, .option))
    checkUI(c.masks.target == nil && c.masks.snap)
    editor.toggleMaskSnap()
    checkUI(!c.masks.snap && c.masks.target == nil)
    editor.toggleMaskSnap()
    checkUI(c.masks.snap)
    c.mouseMoved(with: event(.mouseMoved, first))
    checkUI(c.masks.target?.matches.count == 1)
    gesture(first)
    checkUI(c.marks.count == 1 && c.masks.matches.count == 1 && c.marks[0].tool == .blackout)
    checkUI(editor.state.privacyIndicator == .detected(1))
    await snapshot("mask-matches")
    checkUI(c.unreviewedSensitiveMask == 0)
    privateBoard.clearContents()
    checkUI(privateBoard.setString("Unchanged", forType: .string))
    editor.copyEdit(to: privateBoard)
    await expectEventually("Copy waits for the sensitive repeat") { editor.attachedSheet != nil }
    let prompt = editor.attachedSheet!
    try? await Task.sleep(for: .milliseconds(300))
    checkUI(prompt.isVisible && prompt.isSheet)
    editor.endSheet(prompt, returnCode: .alertThirdButtonReturn)
    await expectEventually("Cancel returns to the editor") { editor.attachedSheet == nil }
    checkUI(privateBoard.string(forType: .string) == "Unchanged" && c.marks.count == 1)
    let openCount = controller.windows.openWindows.count
    editor.savePNG()
    await expectEventually("Save pauses before a destination is requested") {
      editor.attachedSheet != nil && !(editor.attachedSheet is NSSavePanel)
    }
    editor.endSheet(editor.attachedSheet!, returnCode: .alertThirdButtonReturn)
    await expectEventually("Cancel leaves the edit open") { editor.attachedSheet == nil }
    editor.sendToAI()
    await expectEventually("A pending match pauses the AI handoff") {
      editor.attachedSheet != nil && controller.windows.openWindows.count == openCount
    }
    editor.endSheet(editor.attachedSheet!, returnCode: .alertThirdButtonReturn)
    await expectEventually("No handoff opens after cancellation") {
      editor.attachedSheet == nil && controller.windows.openWindows.count == openCount
    }
    editor.choose(.arrow)
    editor.copyEdit(to: privateBoard)
    await expectEventually("Unreviewed repeats survive a tool change") {
      editor.attachedSheet != nil
    }
    editor.endSheet(editor.attachedSheet!, returnCode: .alertFirstButtonReturn)
    await expectEventually("Review applies the other mask before copying") {
      editor.attachedSheet == nil && c.marks.count == 2 && privateBoard.data(forType: .png) != nil
    }
    checkUI(
      c.masks.matches.isEmpty && c.selectedMasks == [0, 1] && c.unreviewedSensitiveMask == nil)
    checkUI(privateBoard.data(forType: .png) == c.png())
    editor.sendToAI()
    guard let handoff = controller.windows.openWindows.last,
      let view = handoff.contentView as? NSHostingView<AIShare>
    else {
      checkUI(false, "The approved editor image did not reach the local handoff")
      return
    }
    let transfer = view.rootView.transfer
    checkUI(transfer.scale == c.imageScale)
    checkUI(transfer.png == privateBoard.data(forType: .png), "The handoff must preserve the reviewed PNG")
    handoff.close()
    logQA("The local handoff receives the exact reviewed PNG")
    editor.back()
    checkUI(c.marks.count == 1 && c.unreviewedSensitiveMask == 0)
    editor.copyEdit(to: privateBoard)
    await expectEventually("Undo restores pending matches") { editor.attachedSheet != nil }
    editor.endSheet(editor.attachedSheet!, returnCode: .alertSecondButtonReturn)
    await expectEventually("Keep visible leaves the repeat unchanged") {
      editor.attachedSheet == nil && c.marks.count == 1 && c.unreviewedSensitiveMask == nil
    }
    checkUI(editor.attachedSheet == nil && privateBoard.data(forType: .png) == c.png())
    editor.forwardMark()
    checkUI(c.marks.count == 2)
    gesture(first)
    gesture(other, nil, .shift)
    checkUI(c.selectedMasks == [0, 1] && editor.state.masks.sensitive)
    editor.setMaskStyle(.blur)
    checkUI(c.marks.allSatisfy { $0.tool == .blur && $0.filterLevel != nil && $0.effect == nil })
    await snapshot("mask-blur")
    editor.setMaskStyle(.pixelate)
    checkUI(c.marks.allSatisfy { $0.tool == .pixelate && $0.filterLevel != nil && $0.effect == nil })
    await snapshot("mask-pixelate")
    editor.setMaskStyle(.blackout)
    checkUI(c.marks.allSatisfy { $0.tool == .blackout && $0.effect == nil })
    checkUI(editor.state.privacyIndicator == .masks(2))
    await snapshot("mask-batch")
    let before = c.marks.map(\.extent)
    c.selectMasks([0])
    gesture(first, CGPoint(x: 203, y: 260))
    let unchanged = privateBoard.changeCount
    editor.copyEdit(to: privateBoard)
    await expectEventually("Moving the first mask reopens review") { editor.attachedSheet != nil }
    editor.endSheet(editor.attachedSheet!, returnCode: .alertThirdButtonReturn)
    await expectEventually("Cancel preserves the clipboard") { editor.attachedSheet == nil }
    checkUI(privateBoard.changeCount == unchanged)
    editor.back()
    c.selectMasks([0])
    c.translateMasks(CGPoint(x: 0, y: 40), dragging: false)
    var cropped: NSImage?
    let savedCrop = c.onCrop
    c.onCrop = { cropped = $0 }
    c.deliverCrop(CGRect(x: before[0].minX, y: before[0].minY, width: 16, height: 10))
    await expectEventually("Partial crop requests review") { editor.attachedSheet != nil }
    editor.endSheet(editor.attachedSheet!, returnCode: .alertSecondButtonReturn)
    await expectEventually("Crop approval applies to the derivative") { cropped != nil }
    c.onCrop = savedCrop
    checkUI(!c.pendingTargets().isEmpty)
    editor.copyEdit(to: privateBoard)
    await expectEventually("Full copy still requires approval") { editor.attachedSheet != nil }
    editor.endSheet(editor.attachedSheet!, returnCode: .alertThirdButtonReturn)
    await expectEventually("Full copy cancelled") { editor.attachedSheet == nil }
    editor.back()
    c.selectMasks([0, 1])
    gesture(first, CGPoint(x: 213, y: 228))
    checkUI(c.marks.map(\.extent) == before.map { $0.offsetBy(dx: 10, dy: 6) })
    editor.back()
    checkUI(c.marks.map(\.extent) == before)
    gesture(first)
    let corner = CGPoint(x: before[0].maxX, y: before[0].maxY)
    gesture(corner)
    checkUI(c.marks[0].extent == before[0], "A handle click alone should not resize the mask")
    gesture(corner, CGPoint(x: corner.x + 14, y: corner.y + 8))
    checkUI(c.marks[0].extent.width > before[0].width)
    editor.back()
    c.selectMasks([0])
    gesture(corner, CGPoint(x: corner.x + 2, y: corner.y + 1), .option)
    checkUI(c.marks.count == 2 && c.marks[0].extent.width == before[0].width + 2)
    editor.back()
    gesture(CGPoint(x: 74, y: 232))
    logQA("Avatar mask: \(String(describing: c.marks.last?.extent)), count \(c.marks.count)")
    checkUI(
      c.marks.count == 3 && c.marks.last!.extent == CGRect(x: 44, y: 203, width: 72, height: 72))
    gesture(CGPoint(x: 542, y: 204), CGPoint(x: 733, y: 278))
    let target = CGRect(x: 550, y: 212, width: 174, height: 58)
    logQA("Snapped manual mask: \(c.marks.last!.extent), expected \(target)")
    checkUI(c.marks.count == 4 && c.marks.last!.extent == target)
    editor.back()
    gesture(CGPoint(x: 542, y: 204), CGPoint(x: 733, y: 278), .option)
    checkUI(
      c.marks.last!.extent == CGRect(x: 542, y: 204, width: 191, height: 74),
      "Unexpected free mask \(c.marks.last!.extent) at zoom \(c.zoom)")
    editor.back()
    c.selectAllMasks()
    checkUI(c.selectedMasks.count == 3)
    editor.copyEdit(to: privateBoard)
    let items = privateBoard.pasteboardItems ?? []
    logQA(
      "Copy edit formats: \((privateBoard.types ?? []).map(\.rawValue)), items \(items.map { $0.types.map(\.rawValue) })"
    )
    checkUI(items.count == 1 && items[0].types == [.png], "Copy edit must write a single PNG")
    checkUI(
      privateBoard.string(forType: .string) == nil && privateBoard.data(forType: .fileURL) == nil)
    let data = privateBoard.data(forType: .png)!
    checkUI(data == c.png() && data != original)
    let result = NSBitmapImageRep(data: data)!
    checkUI(result.pixelsWide == NSBitmapImageRep(data: original)!.pixelsWide)
    func checkOpaquePixels(_ result: NSBitmapImageRep) {
      let scale = CGFloat(result.pixelsWide) / c.source.size.width
      for rect in c.marks.map(\.extent) {
        let x0 = Int((rect.minX * scale).rounded())
        let x1 = Int((rect.maxX * scale).rounded())
        let y0 = Int((rect.minY * scale).rounded())
        let y1 = Int((rect.maxY * scale).rounded())
        for y in y0..<y1 {
          for x in x0..<x1 {
            let color = result.colorAt(x: x, y: result.pixelsHigh - 1 - y)!.usingColorSpace(.sRGB)!
            checkUI(color.alphaComponent == 1 && color.brightnessComponent < 0.01)
          }
        }
      }
    }
    checkOpaquePixels(result)
    if let conversion = privateBoard.data(forType: .tiff) {
      let converted = NSBitmapImageRep(data: conversion)!
      checkUI(
        converted.pixelsWide == result.pixelsWide && converted.pixelsHigh == result.pixelsHigh)
      checkOpaquePixels(converted)
      logQA("AppKit TIFF conversion preserves every covered pixel")
    }
    checkUI(c.applyMasks([c.marks[0].extent], kind: .blur))
    checkOpaquePixels(NSBitmapImageRep(data: c.png()!)!)
    editor.back()
    c.selectAllMasks()
    try! data.write(to: dir.appendingPathComponent("mask-output.png"))
    c.keyDown(
      with: NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: 0, windowNumber: editor.windowNumber, context: nil, characters: "\u{7f}",
        charactersIgnoringModifiers: "\u{7f}", isARepeat: false, keyCode: 51)!)
    checkUI(c.marks.isEmpty && c.png() == original)
    editor.back()
    checkUI(c.marks.count == 3 && c.png() == data)
    logQA(
      "Mask hover, optional matches, batch effects, edit, snap, bypass, delete, undo and PNG-only copy OK"
    )
  }
#endif
