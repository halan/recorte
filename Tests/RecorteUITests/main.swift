#if DEBUG
  import AppKit
  import AVKit
  import Capture
  import ImageEditing
  import MacAdapters
  import Privacy
  import Sharing
  import SwiftUI
  import VideoStudio
  @testable import RecorteApp

  ScreenAccessProbe.handleCommandLine()
  // Run before AppKit starts. This child never requests or changes any permission.
  if CommandLine.arguments.dropFirst().first == "--check-signing-history" {
    guard CommandLine.arguments.count == 3, let data = Data(base64Encoded: CommandLine.arguments[2])
    else { exit(1) }
    UserDefaults.standard.setVolatileDomain(
      [ScreenGrantHistory.key: data], forName: UserDefaults.argumentDomain)
    switch ScreenGrantHistory.deniedHint() {
    case .normal: exit(20)
    case .changed: exit(21)
    case .unknownLocalBuild: exit(22)
    }
  }

  let dir = Bundle.main.bundleURL.deletingLastPathComponent()
  var report = ""
  func logQA(_ s: String) {
    print(s)
    report += s + "\n"
    try! report.write(
      to: dir.appendingPathComponent("screen-tests.txt"), atomically: true, encoding: .utf8)
  }
  /// A failed scripted check should leave a readable report and a nonzero status
  /// without asking the person at the Mac to relaunch a crashed test bundle.
  func checkUI(
    _ condition: Bool, _ message: String = "", file: StaticString = #fileID, line: UInt = #line
  ) {
    guard !condition else { return }
    logQA("FAILED \(file):\(line) \(message)")
    exit(EXIT_FAILURE)
  }

  @MainActor private func documentCameraSharing(_ controller: AppController) {
    let recording = NSImage(contentsOf: dir.appendingPathComponent("recording.png"))!
    let image = recording.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    let plain = host(AIShare(image: image), L("Send to AI"))
    documentWindow(plain, "ai-image")
    plain.close()
    let handoff = host(AIShare(image: image, mcp: true), L("Send to AI"))
    controller.presentWindow(handoff)
    documentWindow(handoff, "ai")
  }

  @MainActor func documentCameraEditor(_ studio: NSWindow) async {
    NSApp.activate(ignoringOtherApps: true)
    studio.makeKeyAndOrderFront(nil)
    try? await Task.sleep(for: .milliseconds(250))
    documentWindow(studio, "video-editor")
    studio.setContentSize(studio.contentMinSize)
    try? await Task.sleep(for: .milliseconds(400))
    documentWindow(studio, "video-editor-compact")
  }

  @MainActor
  func exerciseUI(_ controller: AppController) {
    GuidedTour.shared.enabled = false
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
      logQA(
        "Menu: "
          + (controller.item.menu?.items.map { $0.title }.joined(separator: ", ") ?? "missing"))
      precondition(controller.panel == nil && controller.item.menu != nil)
      if CommandLine.arguments.dropFirst().first == "--suite" {
        guard CommandLine.arguments.count > 2 else { checkUI(false, "Expected suite name"); return }
        Task { @MainActor in await exerciseSuite(CommandLine.arguments[2], controller) }
        return
      }
      verifyStatusMenu(controller)
      let guide = PermissionGuide.shared
      let visible = NSScreen.main!.visibleFrame
      for pane in [PermissionPane.screen, .accessibility] {
        guide.present(pane, settings: visible.insetBy(dx: 100, dy: 60), visible: visible)
        let panel = guide.panel!
        checkUI(panel.isVisible && visible.contains(panel.frame) && panel.canBecomeKey)
        guard let layer = guide.overlay, layer.isVisible, layer.ignoresMouseEvents,
          let arrow = layer.contentView as? PermissionArrow
        else {
          checkUI(false, "The arrow must not intercept the drag")
          return
        }
        checkUI(
          layer.parent === panel
            && (arrow.pointsRight ? layer.frame.maxX > panel.frame.maxX : layer.frame.maxY > panel.frame.maxY)
        )
        documentPermission(panel, arrow: arrow, pane: pane)
        let root = panel.contentView!
        @MainActor func handle(in view: NSView) -> NSView? {
          if view is AppDragHandle.Source { return view }
          for child in view.subviews {
            if let match = handle(in: child) { return match }
          }
          return nil
        }
        guard let source = handle(in: root) else {
          checkUI(false, "Missing permission drag source")
          return
        }
        let icon = source.convert(NSPoint(x: 36, y: source.bounds.midY), to: root.superview)
        checkUI(root.hitTest(icon) === source, "The app icon must receive the drag")
        let center = panel.convertToScreen(source.convert(source.bounds, to: nil)).minX + 24
        if pane == .accessibility {
          checkUI(arrow.pointsRight && layer.frame.maxX < visible.minX + 300)
          checkUI(
            abs(layer.frame.midY - panel.convertToScreen(source.convert(source.bounds, to: nil)).midY) < 1)
        } else {
          checkUI(abs(center - layer.frame.midX) < 1, "Arrow aligned over draggable icon")
        }
        if pane == .screen { panel.cancelOperation(nil) } else { checkUI(controller.ensureScreenAccess()) }
        checkUI(!panel.isVisible && guide.panel == nil && !layer.isVisible && guide.overlay == nil)
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("guide-only").path) {
        Task { @MainActor in
          verifyPermissionPrompt()
          await verifyPermissionReport()
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      precondition(
        NSApp.activationPolicy() == .accessory && controller.applicationDockMenu(NSApp) == nil)
      logQA("Silent launch OK")
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("window-only").path) {
        Task { @MainActor in
          await verifyWindowSelection()
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      verifyLocalTools(controller)
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("local-tools-only").path) {
        logQA("Finished")
        NSApp.terminate(nil)
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("tips-only").path) {
        Task { @MainActor in
          await verifyGuidedTour(controller)
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("video-only").path) {
        Task { @MainActor in
          let fixture = dir.appendingPathComponent("studio-demo.recortevideo")
          controller.editVideo(fixture)
          await expectEventually("The video editor opens a saved project") {
            controller.windows.openWindows.last?.contentView is NSHostingView<MovieEditor>
          }
          // Let AVFoundation finish decoding the filmstrip for documentation snapshots.
          try? await Task.sleep(for: .seconds(5))
          let editor = controller.windows.openWindows.last!
          checkUI(editor.appearance?.name == .darkAqua)
          documentWindow(editor, "video-editor")
          editor.setContentSize(editor.contentMinSize)
          try? await Task.sleep(for: .milliseconds(400))
          documentWindow(editor, "video-editor-compact")
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("placement-only").path) {
        Task { @MainActor in
          await verifyScreenshotPlacement(controller)
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("insertion-only").path) {
        Task { @MainActor in
          await verifyScreenshotPlacement(controller)
          verifyTextHandoff()
          await verifyCollection()
          await verifyVideoInsertion(controller)
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("privacy-only").path) {
        Task { @MainActor in
          await verifyInlinePrivacy(controller)
          await verifyEditorMasks(controller)
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("objects-only").path) {
        Task { @MainActor in
          await verifyScreenshotPlacement(controller)
          verifyTextHandoff()
          await verifyCollection()
          await verifyVideoInsertion(controller)
          await verifyArrowEditing(controller)
          verifySettings(controller)
          await verifyMarker(controller)
          await verifyInlinePrivacy(controller)
          await verifyEditorMasks(controller)
          let sample = contactCard()
          let scan = PrivacyScan(
            sample.cgImage(forProposedRect: nil, context: nil, hints: nil)!,
            book: PrivacyRuleBook())
          controller.openPrivacyReview(scan, scale: sample.pixelScale)
          let review = controller.windows.openWindows.last as! Editor
          await verifyPrivacyInspector(review)
          review.appearance = NSAppearance(named: .aqua)
          try? await Task.sleep(for: .milliseconds(200))
          documentWindow(review, "privacy")
          review.close()
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("details-only").path) {
        Task { @MainActor in
          await verifyCaptureDetails()
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("selection-only").path) {
        Task { @MainActor in
          await verifyMessageCapture(controller)
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("settings-only").path) {
        NSApp.activate(ignoringOtherApps: true)
        verifySettings(controller)
        logQA("Finished")
        NSApp.terminate(nil)
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("camera-only").path) {
        Task { @MainActor in
          await verifyCameraPreview()
          verifyRecordingOverlay()
          documentCameraSharing(controller)
          let source = try! await makeStudioFixture(markerSample())
          controller.editVideo(try! await cameraProject(source))
          await expectEventually("The camera project opens") {
            controller.windows.openWindows.last?.contentView is NSHostingView<MovieEditor>
          }
          let studio = controller.windows.openWindows.last!
          try? await Task.sleep(for: .seconds(2))
          await documentCameraEditor(studio)
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("recording-only").path) {
        Task { @MainActor in
          await verifyCameraPreview()
          verifyRecordingOverlay()
          let movie = try! await makeStudioFixture(markerSample())
          await verifyRecordingDelivery(controller, movie: movie)
          try? FileManager.default.removeItem(at: movie)
          logQA("Finished")
          NSApp.terminate(nil)
        }
        return
      }
      controller.presentPanel()
      let launcher = controller.panel!.contentView!
      let bitmap = launcher.bitmapImageRepForCachingDisplay(in: launcher.bounds)!
      launcher.cacheDisplay(in: launcher.bounds, to: bitmap)
      let png = bitmap.representation(using: .png, properties: [:])!
      try! png.write(to: dir.appendingPathComponent("panel.png"))
      let img = NSImage(data: png)!

      let sample = contactCard()
      let book = PrivacyRuleBook()
      let privacyScan = PrivacyScan(
        sample.cgImage(forProposedRect: nil, context: nil, hints: nil)!, book: book)
      privacyScan.start()
      let cg = bitmap.cgImage!
      let horizontal = ScrollSession()
      horizontal.sideways = true
      let half = cg.width / 2
      for x in [0, half / 2, cg.width - half] {
        let frame = quarterTurn(
          cg.cropping(to: CGRect(x: x, y: 0, width: half, height: cg.height))!, clockwise: true)!
        var next = horizontal.document
        let result = next.append(
          frame, alignment: horizontal.last.flatMap { alignFrames($0, frame) })
        horizontal.accept(result, next, image: frame, thumbnail: frame)
      }
      let stitched = horizontal.output()!
      logQA("Horizontal: \(stitched.width) expected=\(cg.width)")
      try! NSBitmapImageRep(cgImage: stitched).representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent("horizontal.png"))
      let session = ScrollSession()
      let viewport = cg.height / 2
      let positions = [
        0, 0, viewport / 4, viewport / 2, viewport / 2, viewport * 3 / 4, cg.height - viewport,
      ]
      var cursor = 0
      session.request = { done in
        let y = positions[min(cursor, positions.count - 1)]
        cursor += 1
        done(cg.cropping(to: CGRect(x: 0, y: y, width: cg.width, height: viewport)))
      }
      session.rect = CGRect(x: 100, y: 200, width: 460, height: 300)
      session.openBar(NSScreen.screens.first!)
      session.begin()
      @MainActor func finishScroll() {
        if cursor < positions.count || session.working {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { finishScroll() }
          return
        }
        session.timer?.invalidate()
        logQA(
          "Scroll: height=\(session.height) expected=\(cg.height) frames=\(session.count), samples=\(cursor)"
        )
        if let out = session.output() {
          try! NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])!.write(
            to: dir.appendingPathComponent("scroll.png"))
        }
        session.close()
      }
      finishScroll()
      let joined = compose([cg, cg], vertical: true, overlap: 10)!
      precondition(
        joined.cgImage(forProposedRect: nil, context: nil, hints: nil)!.height == cg.height * 2 - 10
      )
      logQA("Composition OK")
      controller.library.add(png)
      logQA("History: " + String(controller.library.shots.count))
      controller.preview(img)
      logQA("Preview: " + String(describing: controller.previews.first!.frame))
      precondition(NSApp.activationPolicy() == .accessory)
      controller.show(img)
      precondition(NSApp.activationPolicy() == .regular)
      Task { @MainActor in
        try? await Task.sleep(for: .seconds(1))
        let w = controller.windows.openWindows.compactMap { $0 as? Editor }.last!
        verifyEditor(w, controller: controller, cg: cg, png: png)
        await verifyArrowEditing(controller)
        await verifyGuidedTour(controller)
        verifyPermissionPrompt()
        await verifyPermissionReport()
        do {
          let text = try recognizeText(cg)
          logQA("OCR: " + String(text.prefix(120)))
        } catch { logQA("OCR failed: " + error.localizedDescription) }
        if let qr = CIFilter(
          name: "CIQRCodeGenerator", parameters: ["inputMessage": Data("recorte-test-42".utf8)])?
          .outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
          let code = CIContext().createCGImage(qr, from: qr.extent)
        {
          let decoded = (try? recognizeText(code)) ?? ""
          logQA("QR: " + String(decoded.contains("recorte-test-42")))
        }
        verifyCapture(controller)
        verifyVisualSelection()
        verifySettings(controller)
        controller.presentWindow(host(Scanned(value: "Sample text"), "Test"))
        logQA("Text window OK")
        Task { @MainActor in
          await verifyEditorOpening(controller)
          let project = dir.appendingPathComponent("studio-demo.recortevideo")
          let clip = dir.appendingPathComponent("source.mov")
          let supplied = [project, clip].first { FileManager.default.fileExists(atPath: $0.path) }
          let movie: URL
          if let supplied {
            movie = supplied
          } else {
            let source = try! await makeStudioFixture(markerSample())
            await verifyCameraPreview()
            await verifyRecordingDelivery(controller, movie: source)
            movie = try! await cameraProject(source)
          }
          controller.editVideo(movie)
          await expectEventually("The video editor opens") {
            controller.windows.openWindows.last?.contentView is NSHostingView<MovieEditor>
          }
          await expectEventually("The on-device scan completes") { privacyScan.complete }
          try? await Task.sleep(for: .milliseconds(800))
          let studio = controller.windows.openWindows.last!
          await documentCameraEditor(studio)
          logQA("Video editor: " + String(describing: studio.contentView!.bounds))
          logQA(
            "Privacy scan: " + privacyScan.findings.map(\.category).joined(separator: ", ")
              + " incomplete=" + String(privacyScan.failed))
          let categories = privacyScan.findings.map(\.category)
          precondition(privacyScan.complete && categories.filter { $0 == "Full name" }.count == 2)
          precondition(["Email", "Phone", "Card number"].allSatisfy(categories.contains))
          let clipboardVersion = NSPasteboard.general.changeCount
          let preferences = UserDefaults.standard
          let domain = preferences.volatileDomain(forName: UserDefaults.argumentDomain)
          var isolated = domain
          isolated["scanPreview"] = false
          isolated["handoffApp"] = ""
          preferences.setVolatileDomain(isolated, forName: UserDefaults.argumentDomain)
          defer { preferences.setVolatileDomain(domain, forName: UserDefaults.argumentDomain) }
          let samplePNG = sample.cgImage(forProposedRect: nil, context: nil, hints: nil)!
            .pngData()!
          controller.preview(sample)
          let anchored = controller.previews.last!
          precondition(!anchored.isMovable && !anchored.isMovableByWindowBackground)
          documentWindow(anchored, "quick-preview")
          let count = controller.previews.count
          controller.library.add(samplePNG, scale: 1, image: sample, origin: CaptureDetails())
          let restored = controller.library.image(controller.library.shots.first!)!
          checkUI(restored !== sample && controller.makePreview(restored, scale: 1) === anchored)
          controller.preview(restored, pinned: true)
          checkUI(controller.previews.last === anchored && anchored.pinned)
          controller.preview(restored)
          checkUI(controller.previews.count == count && !anchored.pinned)
          checkUI(controller.makeAreaPicker(includingPreviews: true).excludedWindowIDs().isEmpty)
          checkUI(controller.makeAreaPicker().excludedWindowIDs().contains(CGWindowID(anchored.windowNumber)))
          logQA("Restored the same Collection item once and kept area capture previews visible")
          await verifyPreviewArrival(controller, older: anchored)
          await verifyPreviewStack(controller, selected: anchored)
          await verifyPreviewOverflow(on: anchored.screen!)
          let actions = (anchored.contentView as! NSHostingView<Quick>).rootView
          actions.scan.start()
          await expectEventually("Preview scan completes") { actions.scan.complete }
          actions.perform(.cover)
          checkUI(actions.scan.coveredPreview != nil && anchored.shot !== sample)
          let coveredShot = anchored.shot
          // Restore during the exit animation (or just after it with Reduce Motion).
          let left = CGPoint(x: -anchored.frame.width / 2, y: 0)
          anchored.beginSwipe()
          checkUI(!anchored.updateSwipe(left, allowExport: true))
          anchored.finishSwipe(left)
          checkUI(anchored.departing || controller.dismissedPreview === anchored)
          controller.preview(restored)
          checkUI(!anchored.departing && anchored.alphaValue == 1 && anchored.shot === coveredShot)
          try? await Task.sleep(for: .milliseconds(350))
          checkUI(controller.dismissedPreview == nil && anchored.isVisible && anchored.shot === coveredShot)
          checkUI(controller.previews.last === anchored && controller.previews.count == count)
          controller.dismissWithUndo(anchored)
          controller.undoDismissal()
          checkUI(controller.previews.last === anchored && anchored.shot === coveredShot)
          controller.dismissWithUndo(anchored)
          controller.preview(restored)
          checkUI(controller.dismissedPreview == nil && controller.previews.last === anchored)
          checkUI(controller.previews.count == count && anchored.shot === coveredShot)
          let covered = NSBitmapImageRep(cgImage: actions.scan.previewPixels)
          for finding in actions.scan.findings {
            let color = covered.colorAt(
              x: Int(finding.rect.midX), y: covered.pixelsHigh - 1 - Int(finding.rect.midY))
            checkUI(color?.brightnessComponent == 0)
          }
          actions.perform(.sendToAI)
          let maskedAI = controller.windows.openWindows.last!
          checkUI(
            (maskedAI.contentView as! NSHostingView<AIShare>).rootView.image
              === actions.scan.previewPixels)
          maskedAI.close()
          actions.perform(.restoreSource)
          checkUI(actions.scan.coveredPreview == nil && anchored.shot === sample)
          logQA("Covered preview, protected handoff and original restoration OK")
          actions.perform(.pin)
          precondition(anchored.pinned && anchored.isMovable)
          actions.perform(.pin)
          precondition(!anchored.pinned && !anchored.isMovable)
          controller.closeOverlay(anchored)
          controller.preview(sample, pinned: true)
          let overlay = controller.previews.last!
          let quick = (overlay.contentView as! NSHostingView<Quick>).rootView
          quick.perform(.sendToAI)
          let ai = controller.windows.openWindows.last!
          let aiImage = (ai.contentView as! NSHostingView<AIShare>).rootView.image
          precondition(!quick.scan.running && !quick.scan.complete && ai.title == L("Send to AI"))
          precondition(aiImage.width == privacyScan.source.width)
          ai.close()
          quick.perform(.privacy)
          let privacy = controller.windows.openWindows.last!
          checkUI((privacy as? Editor)?.state.privacy?.scan === quick.scan)
          precondition(quick.scan.running || quick.scan.complete)
          privacy.close()
          controller.closeOverlay(overlay)
          let copy = maskedImage(
            privacyScan.source, findings: privacyScan.findings, style: .pixelate)!
          let editor = Editor(NSImage(cgImage: copy, size: .zero), router: controller)
          editor.canvas.marks = [
            Mark(
              tool: .rectangle, a: CGPoint(x: 5, y: 5), b: CGPoint(x: 35, y: 35),
              color: .black, fill: ShapeAppearance(style: .solid))
          ]
          let dragged = NSBitmapImageRep(cgImage: editor.state.dragSource.render()!)
          precondition(
            dragged.colorAt(x: 15, y: dragged.pixelsHigh - 15)!.brightnessComponent < 0.01)
          editor.sendToAI()
          let edited = (controller.windows.openWindows.last!.contentView as! NSHostingView<AIShare>)
            .rootView.image
          precondition(edited.pngData() == editor.canvas.png())
          controller.windows.openWindows.last!.close()
          let previousWindows = controller.windows.openWindows.count
          let source = editor.canvas.png(framed: false)
          editor.reviewPrivacy()
          checkUI(controller.windows.openWindows.count == previousWindows)
          checkUI(editor.state.privacy?.scan.source.pngData() == source)
          editor.close()
          precondition(clipboardVersion == NSPasteboard.general.changeCount)
          logQA(
            "Separate editor and preview actions OK. Opening AI did not start a scan or change the clipboard."
          )
          let board = NSPasteboard.withUniqueName()
          let temp = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
          defer {
            board.releaseGlobally()
            try? FileManager.default.removeItem(at: temp)
          }
          let transfer = AITransfer(image: edited, store: FileCaptureStore(directory: temp))
          let direct = try! transfer.copy(to: board, instruction: nil)
          precondition(direct == nil && board.data(forType: .png) == edited.pngData())
          let token = try! transfer.copy(to: board, instruction: "Test request")!
          let request = board.string(forType: .string)!
          precondition(
            request.contains(token) && request.contains("Test request")
              && board.data(forType: .png) == nil)
          precondition(
            transfer.store.consume(token) == edited.pngData()
              && transfer.store.consume(token) == nil)
          logQA("Image and MCP token verified on a private pasteboard")
          documentCameraSharing(controller)
          let suite = "recorte.tests.privacy." + UUID().uuidString
          let testDefaults = UserDefaults(suiteName: suite)!
          defer { testDefaults.removePersistentDomain(forName: suite) }
          let rules = PrivacyRuleBook(repository: PreferencesRuleRepository(defaults: testDefaults))
          rules.update { value in
            value.set(
              value.signature(for: "Demo-101")!, action: .mask, category: "Custom text",
              label: "Project code")
            value.set(
              value.signature(for: "202-555-0124")!, action: .ignore, category: "Phone",
              label: "Support line")
          }
          precondition(
            PrivacyRuleBook(repository: PreferencesRuleRepository(defaults: testDefaults)).rules
              == rules.rules)
          logQA("Privacy rules reload from an isolated preferences suite")
          let hover = Quick(
            image: sample, pinned: false, scan: privacyScan, perform: { _ in }, hover: true)
          let hoverWindow = OverlayPanel(sample)
          let hoverSize = PreviewStack().size
          hoverWindow.contentView = NSHostingView(
            rootView: hover.frame(width: hoverSize.width, height: hoverSize.height))
          hoverWindow.setContentSize(hoverSize)
          documentWindow(hoverWindow, "quick-actions")
          let hoverContent = hoverWindow.contentView!
          let center = CGPoint(x: hoverContent.frame.midX, y: hoverContent.frame.midY)
          checkUI(
            hoverContent.hitTest(center) is ScreenshotDrag.Handle,
            "Hover controls blocked the drag surface")
          hoverWindow.close()
          let list = host(RuleManager(book: rules).frame(width: 470, height: 340), L("Privacy"))
          documentWindow(list, "rules")
          list.close()
          let add = host(RuleForm(book: rules, draft: RuleDraft()), L("Privacy"))
          documentWindow(add, "rule-add")
          add.close()
          let ignore = host(
            RuleForm(
              book: rules,
              draft: RuleDraft(
                signature: rules.rules.entries.last!.id,
                category: "Phone", action: .ignore)), L("Privacy"))
          documentWindow(ignore, "rule-ignore")
          ignore.close()
          controller.openPrivacyReview(privacyScan, scale: sample.pixelScale)
          let review = controller.windows.openWindows.last as! Editor
          await verifyPrivacyInspector(review)
          review.appearance = NSAppearance(named: .aqua)
          try? await Task.sleep(for: .milliseconds(200))
          documentWindow(review, "privacy")
          for style in MaskStyle.allCases {
            let processed = maskedImage(
              privacyScan.source, findings: privacyScan.findings, style: style)!
            let rep = NSBitmapImageRep(cgImage: processed)
            if style == .cover {
              for item in privacyScan.findings {
                let pixel = rep.colorAt(
                  x: Int(item.rect.midX), y: processed.height - Int(item.rect.midY))!
                precondition(pixel.brightnessComponent < 0.01 && pixel.alphaComponent == 1)
              }
            }
            try! rep.representation(using: .png, properties: [:])!.write(
              to: dir.appendingPathComponent(style.rawValue + ".png"))
          }
          if !session.closed { logQA("Scroll unfinished") }
          if FileManager.default.fileExists(
            atPath: dir.appendingPathComponent("inspect-studio").path)
          {
            logQA("Ready for inspection")
          } else {
            await verifyMarker(controller)
            await verifyDock(controller)
            await verifyMessageCapture(controller)
            await verifyWindowSelection()
            await verifyWindowSampling()
            await verifyScreenshotPlacement(controller)
            verifyTextHandoff()
            if CommandLine.arguments.dropFirst().first == "--collection-checked" {
              let result = try? String(
                contentsOf: dir.appendingPathComponent("collection-tests.txt"), encoding: .utf8)
              checkUI(
                result?.contains("\nSuite collection\n") == true && result?.hasSuffix("Finished\n") == true)
              logQA("Collection passed in its own process")
            } else {
              await verifyCollection()
              await verifyCaptureDetails()
            }
            await verifyVideoInsertion(controller)
            await verifyInlinePrivacy(controller)
            await verifyEditorMasks(controller)
            if supplied == nil { try? FileManager.default.removeItem(at: movie) }
            logQA("Finished")
            NSApp.terminate(nil)
          }
        }
      }
    }

  }

  MainActor.assumeIsolated {
    let language = Bundle.main.preferredLocalizations.first ?? "unknown"
    let version =
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    logQA("Recorte \(version) · \(language) · UI tests")
    let controller = AppController(
      screenPermission: ScreenCapturePermission(preflight: { true }),
      privacyRules: PrivacyRuleBook())
    exerciseUI(controller)
    runApplication(with: controller)
  }
#else
  fatalError("Use a debug build for UI tests.")
#endif
