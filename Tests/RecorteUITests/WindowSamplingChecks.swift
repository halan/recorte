#if DEBUG
  import AppKit
  import Capture
  import ScreenCaptureKit
  @testable import RecorteApp

  /// Sample only a synthetic window owned by this test process. Never request
  /// permission, record a display or fall back to another window.
  @MainActor
  func verifyWindowSampling() async {
    let message = MessageFixture()
    let size = MessageFixture.viewport.size
    let window = NSWindow(
      contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.hasShadow = false
    window.backgroundColor = .white
    let scroll = NSScrollView(frame: CGRect(origin: .zero, size: size))
    let surface = NSImageView(
      frame: CGRect(x: 0, y: 0, width: message.thread.width, height: message.thread.height))
    surface.image = NSImage(cgImage: message.thread, size: surface.frame.size)
    surface.imageScaling = .scaleNone
    scroll.documentView = surface
    scroll.hasHorizontalScroller = false
    scroll.hasVerticalScroller = false
    window.contentView = scroll
    window.center()
    window.orderFrontRegardless()
    defer { window.close() }
    window.display()
    try? await Task.sleep(for: .milliseconds(300))
    // Exercise a real scroll view even when Screen Recording is not granted.
    // Only AppKit draws into this bitmap. No desktop or other app is sampled.
    await checkScrollView(scroll, surface: surface, message: message, target: nil)
    guard CGPreflightScreenCaptureAccess() else {
      logQA("ScreenCaptureKit skipped without existing screen permission")
      return
    }
    let id = CGWindowID(window.windowNumber)
    let pid = ProcessInfo.processInfo.processIdentifier
    guard
      let list = try? await SCShareableContent.excludingDesktopWindows(
        true, onScreenWindowsOnly: true),
      let target = list.windows.first(where: {
        $0.windowID == id && $0.owningApplication?.processID == pid
      })
    else {
      logQA("Live window sampling unavailable for the synthetic test window")
      return
    }
    await checkScrollView(scroll, surface: surface, message: message, target: target)
  }

  @MainActor
  private func checkScrollView(
    _ scroll: NSScrollView, surface: NSView, message: MessageFixture, target: SCWindow?
  ) async {
    let method = target == nil ? "AppKit" : "ScreenCaptureKit"
    let size = MessageFixture.viewport.size
    let session = ScrollSession()
    defer { session.close() }
    session.rect = CGRect(origin: .zero, size: size)
    if let target {
      session.filter = SCContentFilter(desktopIndependentWindow: target)
      session.config.ignoreShadowsSingleWindow = true
      session.config.showsCursor = false
      session.config.width = Int(size.width)
      session.config.height = Int(size.height)
    } else {
      session.request = { complete in
        let bitmap = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
        scroll.cacheDisplay(in: scroll.bounds, to: bitmap)
        complete(bitmap.cgImage)
      }
    }
    let last = message.body.height - Int(size.height)
    var offset = 0
    var frame = 0
    while true {
      let bottom = surface.bounds.height - CGFloat(message.origin + offset) - size.height
      scroll.contentView.scroll(to: CGPoint(x: MessageFixture.viewport.minX, y: bottom))
      scroll.reflectScrolledClipView(scroll.contentView)
      scroll.window?.displayIfNeeded()
      if target != nil { try? await Task.sleep(for: .milliseconds(250)) }
      session.tick()
      await expectEventually("Window frame captured", log: false) { !session.working }
      logQA("\(method) frame \(frame) at \(offset), rows \(session.height)")
      checkUI(session.height == offset + Int(size.height) && !session.paused)
      if offset == last { break }
      offset = min(last, offset + 151)
      frame += 1
    }
    var delivered: [Data] = []
    session.onCapture = { delivered.append($0) }
    session.finish()
    session.finish()
    await expectEventually("Finish delivers once without a review") { session.closed }
    checkUI(session.reviewWindow == nil && delivered.count == 1)
    checkUI(session.metadata?.document.joins.count == frame)
    guard let output = NSBitmapImageRep(data: delivered[0])?.cgImage else {
      checkUI(false, "No scroll view output")
      return
    }
    checkUI(output.width == message.body.width && output.height == message.body.height)
    func ink(_ image: CGImage) -> [Bool] {
      let w = image.width
      let h = image.height
      let context = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
      context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
      let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
      return (0..<(w * h)).map { pixels[$0] < 180 }
    }
    let reference = ink(message.body)
    let captured = ink(output)
    let differences = zip(reference, captured).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
    logQA("\(method) compared \(reference.count) pixels, \(differences) ink differences")
    // Color conversions and display resampling can vary slightly across displays.
    checkUI(differences < reference.count / 100)
    try! delivered[0].write(to: dir.appendingPathComponent("scroll-\(method).png"))
    logQA("\(method) joined the live synthetic scroll view at the expected dimensions")
  }
#endif
