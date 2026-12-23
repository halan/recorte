#if DEBUG
  import AppKit
  import Capture
  import SwiftUI
  @testable import RecorteApp

  @MainActor
  func verifyMessageCapture(_ controller: AppController) async {
    let fixture = MessageFixture()
    let full = fixture.screenshot(offset: 0)
    let display = MessageFixture.screen
    let viewport = MessageFixture.viewport
    let selection = RegionWindow(
      contentRect: display, styleMask: .borderless, backing: .buffered, defer: false)
    selection.isReleasedWhenClosed = false
    let view = RegionView(frame: display)
    selection.contentView = view
    let smartBox = await verifySmartSelection(in: selection, view: view, image: full)
    view.snapshot = full
    view.freeze = true
    view.scrolling = true
    let domain = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    var prefs = domain
    prefs["scrollSnap"] = true
    prefs["magnifier"] = false
    UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
    defer { UserDefaults.standard.setVolatileDomain(domain, forName: UserDefaults.argumentDomain) }
    var selected: CGRect?
    view.finish = { selected = $0 }
    func mouse(_ kind: NSEvent.EventType, _ point: CGPoint, window: NSWindow) -> NSEvent {
      NSEvent.mouseEvent(
        with: kind, location: point, modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    let start = CGPoint(x: viewport.minX, y: display.height - viewport.minY - 3)
    let end = CGPoint(x: viewport.maxX, y: display.height - viewport.maxY)
    view.mouseDown(with: mouse(.leftMouseDown, start, window: selection))
    view.mouseDragged(with: mouse(.leftMouseDragged, end, window: selection))
    let rep = view.bitmapImageRepForCachingDisplay(in: display)!
    view.cacheDisplay(in: display, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent("message-selection.png"))
    view.mouseUp(with: mouse(.leftMouseUp, end, window: selection))
    selection.close()
    checkUI(selected == smartBox)
    let box = smartBox
    let locked = CGRect(
      x: box.minX, y: display.height - box.maxY, width: box.width, height: box.height)
    logQA("Scrolling selection: \(locked), expected \(viewport)")
    checkUI(locked == viewport)
    await checkAutoScroll(fixture, in: locked, review: false)
    await checkAutoScroll(fixture, in: locked, review: true)
    await checkFinalColumn(fixture, in: locked)
    let session = ScrollSession()
    session.rect = locked
    session.openBar(NSScreen.screens[0])
    session.scale = 1
    session.presentReview = { window in controller.presentWindow(window) }
    var exported: Data?
    session.onCapture = { exported = $0 }
    var position = 0
    session.request = { complete in
      let frame = fixture.screenshot(offset: position)
      complete(frame.cropping(to: locked))
    }
    let finish = fixture.body.height - Int(locked.height) + 118
    let steps = [148, 179, 151, 167]
    var index = 0
    while true {
      session.tick()
      await expectEventually("Frame accepted", log: false) { !session.working }
      logQA("Message frame \(index) at \(position), total \(session.height)")
      checkUI(session.height == position + Int(locked.height))
      checkUI(locked == session.rect && exported == nil)
      if session.count == 3 {
        session.authorizeAuto = { false }
        session.targetAt = { _ in ScrollTarget(pid: 42, window: 12) }
        let guide = PermissionGuide(allowed: { $0 == .screen }, launch: { _ in false })
        session.showScrollingGuide = { done in
          guide.show([.screen, .accessibility]) { _ in done() }
        }
        session.toggleAuto()
        checkUI(guide.summary?.isVisible == true && guide.report?.granted == [.screen])
        checkUI(session.count == 3 && !session.closed && session.needsAccessibility)
        checkUI(session.panel?.isVisible == false && session.border?.isVisible == false)
        session.tick()
        checkUI(!session.working && exported == nil)
        guide.dismiss()
        checkUI(session.panel?.isVisible == true && session.border?.isVisible == true)
        checkUI(session.resumeAfterGuide() && session.count == 3 && !session.automatic)
      }
      if position == finish { break }
      position = min(finish, position + steps[index % steps.count])
      index += 1
    }
    documentWindow(session.panel!, "scroll-controls")
    session.reviewOnFinish = true
    session.finish()
    await expectEventually("The final frame is stable before the review opens") {
      session.reviewWindow != nil
    }
    let review = session.reviewWindow!
    review.appearance = NSAppearance(named: .aqua)
    let model = (review.contentView as! NSHostingView<ScrollReview>).rootView.model
    checkUI(
      model.cuts.firstMargin == 12 && model.cuts.range.count == fixture.body.height + 118)
    checkUI(exported == nil && model.warning == nil)
    func findCanvas(_ node: NSView) -> ScrollReviewCanvas? {
      if let canvas = node as? ScrollReviewCanvas { return canvas }
      for child in node.subviews {
        if let found = findCanvas(child) { return found }
      }
      return nil
    }
    await expectEventually("Review uses a scrollable image") {
      findCanvas(review.contentView!) != nil
    }
    let canvas = findCanvas(review.contentView!)!
    let original = model.cuts.range
    for code: UInt16 in [126, 125] {
      let key = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
        windowNumber: review.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
        isARepeat: false, keyCode: code)!
      canvas.keyDown(with: key)
      checkUI(model.focus == (code == 126 ? .start : .end) && model.cuts.range == original)
    }
    let p = canvas.convert(
      CGPoint(x: canvas.bounds.midX, y: canvas.y(fixture.body.height + 8)), to: nil)
    canvas.mouseDown(with: mouse(.leftMouseDown, p, window: review))
    canvas.mouseUp(with: mouse(.leftMouseUp, p, window: review))
    checkUI(model.cuts.end == fixture.body.height)
    model.nudge(-1)
    checkUI(model.cuts.end == fixture.body.height - 1)
    model.nudge(1)
    checkUI(model.cuts.end == fixture.body.height, "Trim nudge should restore the last row")
    try? await Task.sleep(for: .milliseconds(220))
    documentWindow(review, "message-review")
    checkUI(model.cuts.end == fixture.body.height, "The cut changed during review")
    for i in model.document.joins.indices {
      model.select(.join(i), scrolling: false)
      // The final join is below the signature, in the excluded reply.
      let row = model.document.joins[i].row
      let expectedEnd = fixture.body.height - (row < fixture.body.height ? 1 : 0)
      for _ in 0..<3 {
        model.nudge(1)
        checkUI(
          model.cuts.end == expectedEnd && model.document.joins[i].adjustment == 1,
          "Join \(i + 1) at \(row), expected \(expectedEnd), got \(model.cuts.end)")
        model.nudge(-1)
        checkUI(
          model.cuts.end == fixture.body.height, "The final cut drifted after restoring a row")
      }
    }
    logQA("All seven joins preserve the final cut through repeated adjustments")
    model.select(.join(1))
    model.nudge(1)
    logQA("Join 2 correction \(model.document.joins[1].adjustment), end \(model.cuts.end)")
    checkUI(model.cuts.end == fixture.body.height - 1)
    try? await Task.sleep(for: .milliseconds(220))
    documentWindow(review, "message-join")
    let unchanged = model.document.joins
    var blocked = 0
    session.ensureScreenAccess = {
      blocked += 1; return false
    }
    model.resume?(model.document)
    checkUI(
      session.reviewWindow === review && session.timer == nil && blocked == 1,
      "A blocked Continue keeps the review intact")
    model.retake?(1)
    checkUI(session.retaking == 1 && !review.isVisible && session.timer == nil)
    session.replaceJoin()
    checkUI(
      !session.replacing && blocked == 2 && model.document.joins == unchanged,
      "A blocked retake cannot sample a frame")
    session.ensureScreenAccess = { true }
    position = 0
    session.replaceJoin()
    await expectEventually("Wrong sample leaves the review intact") { !session.replacing }
    checkUI(session.retaking == 1 && model.document.joins == unchanged)
    position = 330
    session.replaceJoin()
    await expectEventually("A single recaptured join restores a missing row") {
      session.retaking == nil && review.isVisible
    }
    checkUI(model.cuts.end == fixture.body.height)
    checkUI(model.document.joins[1].adjustment == 0 && model.document.count == session.count)
    checkUI(exported == nil)
    model.export()
    await expectEventually("Only confirmation delivers the reviewed PNG") {
      exported != nil && session.closed
    }
    let png = exported!
    try! png.write(to: dir.appendingPathComponent("message-output.png"))
    let expected = fixture.body
    let actual = NSBitmapImageRep(data: png)!.cgImage!
    checkUI(actual.width == expected.width && actual.height == expected.height)
    func pixels(_ image: CGImage) -> Data {
      let ctx = CGContext(
        data: nil, width: image.width, height: image.height,
        bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
      return Data(bytes: ctx.data!, count: 4 * image.width * image.height)
    }
    let source = pixels(expected)
    let result = pixels(actual)
    let differences = zip(source, result).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
    logQA(
      "Second message \(actual.width) × \(actual.height), \(session.count) frames, \(differences) differing channels"
    )
    checkUI(differences == 0)
    await verifyScrollEditing(controller, data: png, metadata: session.metadata!)
    logQA(
      "The second message matches its reference from first line through signature, with no other chrome or reply"
    )
  }

  @MainActor
  private func verifyScrollEditing(_ controller: AppController, data: Data, metadata: ScrollMetadata) async {
    let image = NSImage(captureData: data, scale: metadata.scale)!
    let preview = controller.makePreview(image, scale: metadata.scale, scroll: metadata)!
    (preview.contentView as! NSHostingView<Quick>).rootView.perform(.annotate)
    let editor = controller.windows.openWindows.last as! Editor
    defer { editor.close() }
    editor.finishOpening()
    editor.setContentSize(NSSize(width: 960, height: 580))
    let canvas = editor.canvas
    checkUI(canvas.scrollMetadata === metadata)
    let original = canvas.png()!
    editor.editScroll()
    let model = editor.state.scrollEdit!
    checkUI(model.cuts.range == metadata.rows)
    model.select(.join(1))
    model.nudge(1)
    checkUI(model.cuts.range.count == metadata.rows.count - 1)
    try? await Task.sleep(for: .milliseconds(220))
    documentWindow(editor, "editor-joins")
    model.discard?()
    checkUI(editor.scrollSurface == nil && canvas.png() == original && !canvas.history.canUndo)
    editor.editScroll()
    let next = editor.state.scrollEdit!
    next.select(.join(1))
    next.nudge(1)
    next.export()
    await expectEventually("Join changes apply in the same editor") { editor.scrollSurface == nil }
    let adjusted = canvas.png()!
    checkUI(NSBitmapImageRep(data: adjusted)?.pixelsHigh == metadata.rows.count - 1)
    editor.back()
    checkUI(canvas.png() == original && canvas.scrollMetadata === metadata)
    editor.forwardMark()
    checkUI(canvas.png() == adjusted)
    checkUI(canvas.applyMasks([CGRect(x: 22, y: 80, width: 80, height: 30)], kind: .blackout))
    editor.editScroll()
    checkUI(editor.state.scrollEdit == nil, "Never uncover a masked source in the join inspector")
    canvas.protect(canvas.marks[0].extent)
    canvas.marks.removeAll()
    editor.editScroll()
    checkUI(editor.state.scrollEdit == nil && !canvas.pendingTargets().isEmpty)
    for (horizontal, review) in [(false, false), (true, false), (false, true)] {
      let failure = ScrollSession()
      failure.document = metadata.document
      failure.count = metadata.document.count
      failure.sideways = horizontal
      failure.request = { $0(nil) }
      failure.onCapture = { _ in checkUI(false, "Unexpected partial export") }
      failure.finish(review: review)
      checkUI(failure.reviewOnFinish == review)
      await expectEventually("A failed sample stays inline until confirmed") { failure.partial }
      checkUI(failure.reviewWindow == nil && !failure.closed && !failure.finishing)
      let expected = failure.output()?.pngData()
      var delivered = 0
      failure.onCapture = { data in
        checkUI(data == expected, "Keep every row and column in the original orientation")
        guard let image = NSBitmapImageRep(data: data) else { checkUI(false); return }
        checkUI(image.pixelsWide == (horizontal ? metadata.document.height : metadata.document.width))
        checkUI(image.pixelsHigh == (horizontal ? metadata.document.width : metadata.document.height))
        delivered += 1
      }
      failure.finish()
      if review {
        checkUI(delivered == 0 && failure.reviewWindow != nil)
        let view = failure.reviewWindow!.contentView as! NSHostingView<ScrollReview>
        view.rootView.model.export()
      }
      await expectEventually("Only explicit confirmation delivers the captured part") { failure.closed }
      checkUI(delivered == 1 && failure.reviewWindow == nil)
    }
  }
#endif

#if DEBUG
  @MainActor
  private func checkFinalColumn(_ fixture: MessageFixture, in viewport: CGRect) async {
    let first = fixture.screenshot(offset: 0).cropping(to: viewport)!
    let second = fixture.screenshot(offset: 103).cropping(to: viewport)!
    let raw = quarterTurn(first, clockwise: false)!
    let last = quarterTurn(second, clockwise: false)!
    for cancel in [true, false] {
      let session = ScrollSession()
      session.sideways = true
      session.request = { $0(raw) }
      session.tick()
      await expectEventually("First horizontal sample") { session.count == 1 }
      var pending: ((CGImage?) -> Void)?
      session.request = { pending = $0 }
      var results = [Data]()
      session.onCapture = { results.append($0) }
      session.tick()
      session.finish()
      checkUI(session.finishing && results.isEmpty && pending != nil)
      session.request = { $0(last) }
      if cancel { session.close() }
      pending?(raw)
      if cancel {
        try? await Task.sleep(for: .milliseconds(120))
        checkUI(results.isEmpty)
      } else {
        await expectEventually("Horizontal delivery after the final sample") { session.closed }
        checkUI(session.output()?.width == raw.width + 103)
        checkUI(results.count == 1 && results.first == session.output()?.pngData())
      }
    }
  }

  @MainActor
  private func checkAutoScroll(_ fixture: MessageFixture, in viewport: CGRect, review: Bool) async {
    let session = ScrollSession()
    defer { session.close() }
    session.rect = viewport
    let footerHeight = review ? 0 : 60
    session.rect.size.height += CGFloat(footerHeight)
    let window = ScrollTarget(pid: 123, window: 45)
    let center = CGPoint(x: session.rect.midX, y: session.rect.midY)
    let end = fixture.body.height - Int(viewport.height)
    var offset = 0
    var steps = 0
    var stalledReads = 0
    var snappedFrom: Int?
    var recovered = false
    var delivered = [Data]()
    session.reviewOnFinish = review
    session.authorizeAuto = { true }
    session.targetAt = { point in
      checkUI(point == center)
      return window
    }
    session.postWheel = { target, point, delta, horizontal in
      checkUI(target == window && point == center && !horizontal)
      if review && steps == 1 {
        snappedFrom = offset
        offset += Int(viewport.height)
      } else if let origin = snappedFrom {
        checkUI(delta > 0)
        offset = origin + Int(delta)
        snappedFrom = nil
        recovered = true
      } else {
        checkUI(delta < 0)
        // After Stop and restart, simulate a section loading at the apparent end.
        if steps < 2 || stalledReads >= 9 { offset = min(end, offset - Int(delta)) }
      }
      steps += 1
      return true
    }
    session.onCapture = { delivered.append($0) }
    var finalReads = 0
    session.request = { done in
      if steps >= 2 && stalledReads <= 9 && snappedFrom == nil {
        if stalledReads == 9 { offset = min(end, offset + 25) }
        stalledReads += 1
      }
      let frame = fixture.screenshot(offset: offset).cropping(to: viewport)
      guard footerHeight > 0, let frame else { done(frame); return }
      let bar = CGContext(
        data: nil, width: frame.width, height: footerHeight, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      bar.setFillColor(gray: 0.18, alpha: 1)
      bar.fill(CGRect(x: 0, y: 0, width: frame.width, height: footerHeight))
      bar.setFillColor(gray: 0.8, alpha: 1)
      bar.fill(CGRect(x: 18, y: 10, width: 160, height: 40))
      bar.setFillColor(gray: steps.isMultiple(of: 2) ? 0.4 : 0.9, alpha: 1)
      bar.fill(CGRect(x: frame.width - 72, y: 10, width: 50, height: 40))
      let pane = CGContext(
        data: nil, width: frame.width, height: frame.height, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      pane.draw(
        MessageFixture.withMenu(frame), in: CGRect(x: 0, y: 0, width: frame.width, height: frame.height))
      for row in 1...5 {
        pane.setFillColor(gray: 0, alpha: 0.05 / CGFloat(row))
        pane.fill(CGRect(x: 0, y: row - 1, width: frame.width, height: 1))
      }
      if offset == end { finalReads += 1 }
      if finalReads > 1 {
        // Redraw both overlays during confirmation without moving the message.
        pane.setFillColor(gray: 0.4, alpha: 1)
        pane.fill(CGRect(x: 410, y: frame.height - 76, width: 136, height: 31))
        bar.fill(CGRect(x: 0, y: 0, width: frame.width, height: footerHeight))
      }
      done(compositePixels([pane.makeImage()!, bar.makeImage()!], vertical: true))
    }
    session.tick()
    await expectEventually("Ready for automatic scrolling") { session.count == 1 }
    session.toggleAuto()
    checkUI(session.automatic && steps == 1)
    session.toggleAuto()
    checkUI(!session.automatic)
    session.tick()
    await expectEventually("Stop leaves the manual capture active") { !session.working }
    checkUI(steps == 1 && !session.closed)
    session.toggleAuto()
    for _ in 0..<80 {
      if session.closed || !session.automatic { break }
      session.tick()
      await expectEventually("Auto sample", log: false) { !session.working || session.closed }
    }
    if review {
      checkUI(recovered)
      await expectEventually("Auto waits for review") { session.reviewWindow != nil }
      checkUI(delivered.isEmpty && !session.closed)
      let view = session.reviewWindow!.contentView as! NSHostingView<ScrollReview>
      view.rootView.model.export()
      await expectEventually("Confirm Auto review") { session.closed }
    }
    checkUI(session.closed && session.reviewWindow == nil && delivered.count == 1)
    checkUI(offset == end && session.metadata?.rows.count == fixture.body.height + footerHeight)
    checkUI(NSBitmapImageRep(data: delivered[0])?.pixelsHigh == fixture.body.height + footerHeight)
    if !review {
      checkUI(finalReads >= 10, "Auto confirms the end despite changing overlays")
      try! delivered[0].write(to: dir.appendingPathComponent("scroll-overlays.png"))
    }
    logQA("Auto delivered the final strip once, review enabled: \(review)")
  }
#endif
