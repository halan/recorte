#if DEBUG
  import AVKit
  import SwiftUI
  import VideoStudio
  @testable import RecorteApp

  @MainActor
  func verifyInlinePrivacy(_ controller: AppController) async {
    let defaults = UserDefaults.standard
    let previous = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    defer { defaults.setVolatileDomain(previous, forName: UserDefaults.argumentDomain) }
    var settings = previous
    settings["scanPreview"] = false
    defaults.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
    let disabled = Editor(contactCard(), router: controller)
    checkUI(disabled.state.observedScan == nil && disabled.state.privacyIndicator == .none)
    disabled.close()

    settings["scanPreview"] = true
    defaults.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
    let sample = contactCard()
    let panel = controller.makePreview(sample, pinned: true, scale: sample.pixelScale)!
    defer { controller.closeOverlay(panel) }
    let actions = (panel.contentView as! NSHostingView<Quick>).rootView
    actions.perform(.annotate)
    let editor = controller.windows.openWindows.last as! Editor
    checkUI(editor.state.observedScan === actions.scan, "Reuse the preview scan")
    defer { editor.close() }
    let canvas = editor.canvas
    editor.choose(.arrow)
    editor.contentView?.layoutSubtreeIfNeeded()
    let unedited = canvas.png()
    await expectEventually("The rail reports visible detections without applying masks") {
      editor.state.privacyIndicator == .detected(5)
    }
    checkUI(editor.state.privacy == nil && canvas.marks.isEmpty && canvas.png() == unedited)
    checkUI(canvas.tool == .arrow && !editor.holdForMatches(resume: { _ in }))
    actions.perform(.cover)
    checkUI(panel.shot !== sample)
    let covered = Editor(panel.shot, router: controller)
    checkUI(covered.state.observedScan !== actions.scan && covered.canvas.source === panel.shot)
    covered.close()
    actions.perform(.restoreSource)
    let viewport = editor.viewport.frame
    let zoom = canvas.zoom
    editor.state.objects = true
    editor.state.choose(.blackout)
    editor.contentView?.layoutSubtreeIfNeeded()
    checkUI(
      editor.viewport.frame == viewport && canvas.zoom == zoom,
      "Privacy must keep the same canvas and zoom controls")
    checkUI(!editor.state.objects && editor.state.privacy == nil && canvas.marks.isEmpty)
    editor.reviewPrivacy()
    let review = editor.state.privacy!
    checkUI(review.scan === actions.scan)
    editor.choose(.arrow)
    await expectEventually("Background privacy scan completed") { !review.pending }
    checkUI(
      !review.findings.isEmpty && canvas.selectedMasks.isEmpty && canvas.tool == .arrow,
      "Late suggestions must not take over the current tool")
    checkUI(editor.state.privacyIndicator == .masks(5))
    review.toggle(review.findings[0])
    checkUI(editor.state.privacyIndicator == .detected(1))
    editor.back()
    checkUI(editor.state.privacyIndicator == .masks(5))
    let pixels = canvas.png()
    editor.toggleInspector()
    editor.state.choose(editor.state.lastMask)
    checkUI(editor.state.inspectorVisible && editor.state.privacy === review)
    checkUI(canvas.png() == pixels && editor.attachedSheet == nil && editor.viewport.frame == viewport)
    editor.setContentSize(CGSize(width: 1100, height: 670))
    try? await Task.sleep(for: .milliseconds(180))
    documentWindow(editor, "privacy-return")
    logQA("Inline privacy retains the canvas, active tool and reviewed pixels")
  }

  @MainActor
  func verifyPrivacyInspector(_ editor: Editor) async {
    let review = editor.state.privacy!
    await expectEventually("Inline privacy scan completed") { !review.pending }
    let canvas = editor.canvas
    checkUI(editor.state.showingMasks && editor.state.inspectorVisible && !editor.state.objects)
    checkUI(!review.findings.isEmpty && review.findings.count == editor.state.maskCount)
    checkUI(canvas.marks.allSatisfy { $0.tool == .pixelate && $0.findingID != nil })
    let item = review.findings[0]
    let original = canvas.png()
    review.toggle(item)
    checkUI(review.index(item) == nil && canvas.png() != original)
    editor.back()
    checkUI(review.index(item) != nil && canvas.png() == original)
    review.reveal(item)
    checkUI(canvas.selectedMasks == [review.index(item)!])
    canvas.changeMaskEffect(to: .blackout)
    checkUI(canvas.png() != original)
    editor.back()
    canvas.selectAllMasks()
    checkUI(canvas.png() == original)
    let count = canvas.marks.count
    editor.reviewPrivacy(rescan: true)
    await expectEventually("A rescan keeps existing suggestions without duplicates") {
      editor.state.privacy?.pending == false
    }
    checkUI(editor.state.privacy?.scan.book === review.scan.book)
    checkUI(canvas.marks.count == count, "Repeated scan added duplicate masks")
    checkUI(canvas.png() == original, "Repeated scan changed exported pixels")
    editor.setContentSize(CGSize(width: 1160, height: 690))
    logQA("Privacy suggestions share editable masks, undo and selection in Properties")
  }
  @MainActor
  func verifyScreenshotPlacement(_ controller: AppController) async {
    let base = markerSample(), addition = contactCard()
    let editor = Editor(base, router: controller)
    controller.presentWindow(editor)
    let canvas = editor.canvas
    canvas.expandsImages = true
    canvas.applyMasks([CGRect(x: 22, y: 29, width: 40, height: 34)], kind: .blackout)
    let original = canvas.png()
    do {
      let url = dir.appendingPathComponent("incoming-test.png")
      defer { try? FileManager.default.removeItem(at: url) }
      try NSBitmapImageRep(data: addition.tiffRepresentation!)!
        .representation(using: .png, properties: [:])!.write(to: url)
      let sheet = NSPanel(
        contentRect: CGRect(x: 0, y: 0, width: 300, height: 120),
        styleMask: [.titled], backing: .buffered, defer: false)
      editor.beginSheet(sheet, completionHandler: nil)
      checkUI(editor.attachedSheet === sheet)
      let cancelled = try Editor.pickedImage(.cancel, url: url)
      checkUI(cancelled == nil && canvas.png() == original)
      guard let imported = try Editor.pickedImage(.OK, url: url) else {
        checkUI(false, "No image from the accepted file")
        return
      }
      try FileManager.default.removeItem(at: url)
      checkUI(editor.placeScreenshot(imported))
      checkUI(canvas.selectedImage != nil && canvas.marks.count == 2)
      editor.endSheet(sheet)
      await expectEventually("Image import closes its sheet") { editor.attachedSheet == nil }
      let rendered = canvas.png()
      let details =
        "base=\(base.size) result=\(canvas.source.size) addition=\(imported.size) "
        + "expand=\(canvas.expandsImages) bytes=\(original?.count ?? 0) → \(rendered?.count ?? 0)"
      logQA("Image import geometry \(details)")
      checkUI(rendered != nil && rendered != original, "Imported image must change the PNG. \(details)")
      checkUI(canvas.source.size.height > base.size.height, "Attach below must grow the canvas. \(details)")
      editor.back()
      checkUI(canvas.png() == original)
      logQA("Import accepted while sheet attached, cancellation, file removal and undo OK")
    } catch { checkUI(false, "File placement failed: \(error)") }
    let center = CGPoint(x: 25, y: 35)
    for side in ScreenshotPlacement.allCases {
      let layout = side.layout(
        base: base.size, addition: addition.size,
        scale: canvas.imageScale, center: center)
      if side == .overlay {
        checkUI(layout.original.contains(layout.extra))
      } else {
        checkUI(!layout.original.intersects(layout.extra))
        checkUI(
          layout.extra.maxY == layout.original.minY || layout.extra.minY == layout.original.maxY
            || layout.extra.maxX == layout.original.minX || layout.extra.minX == layout.original.maxX)
      }
      checkUI(editor.insertScreenshot(addition, layout: layout))
      checkUI(canvas.marks.last?.tool == .image && canvas.source.size == layout.size)
      checkUI(canvas.marks.first?.extent.minX == 22 + layout.original.minX)
      let joined = canvas.png()
      checkUI(joined != nil && joined != original)
      editor.back()
      checkUI(canvas.source === base && canvas.png() == original)
      editor.forwardMark()
      checkUI(canvas.png() == joined)
      editor.back()
    }
    canvas.dragging = true
    checkUI(!editor.placeScreenshot(addition))
    canvas.dragging = false
    checkUI(canvas.png() == original && canvas.selectedImage == nil)
    checkUI(editor.placeScreenshot(addition))
    checkUI(canvas.selectedImage?.maxY == canvas.originalFrame?.minY && canvas.originalFrame != nil)
    editor.back()
    checkUI(canvas.source === base && canvas.png() == original)
    editor.placeScreenshot(addition, at: CGPoint(x: base.size.width / 2, y: base.size.height / 2))
    try? await Task.sleep(for: .milliseconds(350))
    checkUI(editor.attachedSheet == nil && canvas.selectedImage != nil)
    func drag(_ from: CGPoint, to end: CGPoint) {
      func event(_ type: NSEvent.EventType, _ p: CGPoint) -> NSEvent {
        let location = canvas.convert(
          CGPoint(
            x: canvas.area.minX + p.x * canvas.zoom,
            y: canvas.area.minY + p.y * canvas.zoom), to: nil)
        return NSEvent.mouseEvent(
          with: type, location: location, modifierFlags: .option,
          timestamp: 0, windowNumber: editor.windowNumber, context: nil,
          eventNumber: 1, clickCount: 1, pressure: 1)!
      }
      canvas.mouseDown(with: event(.leftMouseDown, from))
      canvas.mouseDragged(with: event(.leftMouseDragged, end))
      canvas.mouseUp(with: event(.leftMouseUp, end))
    }
    let initial = canvas.selectedImage!
    drag(CGPoint(x: initial.maxX, y: initial.maxY), to: CGPoint(x: initial.midX, y: initial.midY))
    let reduced = canvas.selectedImage!
    checkUI(initial.origin == reduced.origin && abs(reduced.width * 2 - initial.width) <= 1)
    let centerPoint = CGPoint(x: reduced.midX, y: reduced.midY)
    let outside = CGPoint(x: base.size.width + 60, y: base.size.height / 2)
    canvas.expandsImages = false
    drag(centerPoint, to: outside)
    checkUI(canvas.source.size == base.size && canvas.selectedImage?.maxX == base.size.width)
    canvas.expandsImages = true
    let fixed = canvas.selectedImage!
    drag(CGPoint(x: fixed.midX, y: fixed.midY), to: outside)
    let expanded = canvas.source.size
    checkUI(expanded.width > base.size.width && canvas.selectedImage?.maxX == expanded.width)
    let placed = canvas.png()
    editor.back()
    checkUI(canvas.source.size == base.size && canvas.marks.last?.extent == fixed)
    editor.forwardMark()
    checkUI(canvas.png() == placed && canvas.source.size == expanded)
    editor.state.selectObject(canvas.marks.count - 1)
    canvas.positionImage(.right)
    checkUI(canvas.selectedImage?.minX == base.size.width)
    let transparent = canvas.renderedImage()!
    let output = NSBitmapImageRep(cgImage: transparent)
    checkUI(output.colorAt(x: transparent.width - 4, y: 4)?.alphaComponent == 0)
    editor.setContentSize(CGSize(width: 1140, height: 680))
    editor.state.backdrop = Backdrop(palette: 0, padding: 6, radius: 2, shadow: 30)
    try? await Task.sleep(for: .milliseconds(300))
    let framed = canvas.renderedImage()!
    checkUI(
      framed.width > transparent.width
        && NSBitmapImageRep(cgImage: framed)
          .colorAt(x: 2, y: 2)?.alphaComponent == 1
    )
    documentWindow(editor, "place-screenshot")
    editor.state.removeSelection()
    checkUI(canvas.source.size == base.size && canvas.marks.count == 1)
    editor.state.backdrop = Backdrop(palette: 5, padding: 0, radius: 0, shadow: 0)
    checkUI(canvas.png() == original, "Removing the image should restore the original and mask")
    editor.close()
    logQA("Overlay and four edge attachments preserve masks, image size, undo and redo")
  }

  @MainActor
  func verifyVideoInsertion(_ controller: AppController) async {
    do {
      let film = try await makeStudioFixture(markerSample())
      let take = try await makeStudioFixture(contactCard())
      defer {
        try? FileManager.default.removeItem(at: film)
        try? FileManager.default.removeItem(at: take)
      }
      controller.editVideo(film)
      await expectEventually("Video window for export and insertion") {
        (controller.windows.openWindows.last?.contentView as? NSHostingView<MovieEditor>)?.rootView.source
          == film
      }
      let window = controller.windows.openWindows.last!
      let view = (window.contentView as! NSHostingView<MovieEditor>).rootView
      let length = view.duration
      let clipboard = NSPasteboard.general.changeCount
      try await view.exportFrame(at: length)
      let image = controller.windows.openWindows.last as! Editor
      checkUI(image.canvas.source.size == view.pixels && image.canvas.marks.isEmpty)
      checkUI(window.isVisible && clipboard == NSPasteboard.general.changeCount)
      image.close()
      try await view.insert(take, at: length / 2)
      let joined = view.source
      checkUI(joined != film && joined != take && view.duration > length)
      defer { if joined != film && joined != take { try? FileManager.default.removeItem(at: joined) } }
      try await view.exportFrame(at: length * 0.75)
      (controller.windows.openWindows.last as! Editor).close()
      view.restore(false)
      checkUI(view.source == film && view.duration == length)
      view.restore(true)
      checkUI(view.source == joined && view.duration > length)
      window.close()
      logQA("Full-size independent frame export, splicing at playhead and source undo/redo OK")
    } catch { checkUI(false, "Video insertion failed \(error)") }
  }
#endif
