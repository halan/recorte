import Capture
import AppKit
import Testing
@testable import RecorteApp

@Test func automaticScrollingRequiresProgressAndAStableEnd() {
  var driver = AutomaticScroll()
  for index in 1...8 {
    #expect(driver.sample(.noMovement) == ([3, 6].contains(index) ? .advance : .wait))
  }
  #expect(driver.sample(.noMovement) == .stalled)
  #expect(driver.sample(.added) == .advance)
  for _ in 1...8 { #expect(driver.sample(.noMovement) != .finish) }
  #expect(driver.sample(.uncertain) == .wait)
  #expect(driver.sample(.noMovement) == .wait)
  #expect(driver.sample(.added) == .advance)
  for _ in 1...8 { #expect(driver.sample(.noMovement) != .finish) }
  #expect(driver.sample(.noMovement) == .finish)
}

@Test func automaticScrollingRejectsAmbiguousJoins() {
  var driver = AutomaticScroll()
  #expect(driver.sample(.added) == .advance)
  #expect(driver.sample(.uncertain) == .wait)
  #expect(driver.sample(.uncertain) == .wait)
  #expect(driver.sample(.uncertain) == .realign)
  #expect(driver.sample(.limit) == .stalled)
  #expect(driver.sample(.failed) == .stalled)
}

@Test func automaticRecoveryIsBoundedAndCannotFinishWithoutNewRows() {
  var driver = AutomaticScroll()
  #expect(driver.sample(.added) == .advance)
  #expect(driver.forwardStep(-80) == -80)
  for step in [40, 20] {
    #expect(driver.sample(.uncertain) == .wait)
    #expect(driver.sample(.uncertain) == .wait)
    #expect(driver.sample(.uncertain) == .backtrack)
    #expect(driver.reverseStep == Int32(step))
  }
  var stuck = driver
  for _ in 1...8 { #expect(stuck.sample(.noMovement) != .finish) }
  #expect(stuck.sample(.noMovement) == .realign)
  for _ in 1...2 { #expect(driver.sample(.uncertain) == .wait) }
  #expect(driver.sample(.uncertain) == .realign)
}

@Test func wheelStepsFollowTheSelectionAxisAndKeepOverlap() {
  let rect = CGRect(x: -1100, y: 240, width: 800, height: 500)
  #expect(AutomaticScroll.delta(in: rect, sideways: false, speed: 1) == -60)
  #expect(AutomaticScroll.delta(in: rect, sideways: false, speed: 2) == -120)
  #expect(AutomaticScroll.delta(in: rect, sideways: true, speed: 3) == -288)
  let tall = CGRect(x: 0, y: 0, width: 1500, height: 3000)
  #expect(AutomaticScroll.delta(in: tall, sideways: false, speed: 3) == -320)
}

@Test @MainActor func rejectedWheelWithTrustDoesNotBlameAccessibility() {
  let session = ScrollSession()
  defer { session.close() }
  session.rect = CGRect(x: 30, y: 40, width: 320, height: 280)
  session.count = 1
  session.authorizeAuto = { true }
  session.targetAt = { _ in ScrollTarget(pid: 123, window: 456) }
  session.postWheel = { _, _, _, _ in false }
  session.toggleAuto()
  #expect(!session.needsAccessibility)
  #expect(session.count == 1 && !session.automatic && !session.closed)
  #expect(session.statusText == L("No movement. Scroll manually."))
}

@Test(arguments: [false, true])
@MainActor func routedWheelMovesNativeContent(sideways: Bool) async throws {
  let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 300, height: 220))
  let panel = NSPanel(contentRect: scroll.frame, styleMask: .borderless, backing: .buffered, defer: false)
  panel.isReleasedWhenClosed = false
  defer { panel.close() }
  panel.contentView = scroll
  scroll.documentView = NSView(frame: CGRect(x: 0, y: 0, width: 1200, height: 1400))
  scroll.contentView.scroll(to: CGPoint(x: 300, y: 500))
  let start = scroll.documentVisibleRect.origin
  let point = CGPoint(x: -380, y: 175)
  let target = ScrollTarget(pid: 123, window: 45)
  var wheel: CGEvent?
  let sent = target.send(
    point, delta: -88, sideways: sideways, authorized: { true },
    recipient: { $0 == point ? target : nil },
    post: { event, tap in
      #expect(tap == .cgSessionEventTap)
      wheel = event
    })
  try #require(sent)
  let event = try #require(wheel)
  #expect(event.location == point && event.flags.isEmpty)
  let native = try #require(NSEvent(cgEvent: event))
  #expect(native.hasPreciseScrollingDeltas)
  scroll.scrollWheel(with: native)
  for _ in 0..<50 where scroll.documentVisibleRect.origin == start {
    try await Task.sleep(for: .milliseconds(10))
  }
  let end = scroll.documentVisibleRect.origin
  #expect(sideways ? end.x > start.x && end.y == start.y : end.y < start.y && end.x == start.x)
}

@Test @MainActor func noWheelForObstructionWindowSwapOrLostTrust() {
  let target = ScrollTarget(pid: 123, window: 45)
  for recipient in [nil, ScrollTarget(pid: 123, window: 46), ScrollTarget(pid: 124, window: 45), target] {
    let sent = target.send(
      .zero, delta: -60, sideways: false, authorized: { recipient != target },
      recipient: { _ in recipient }, post: { _, _ in Issue.record("Wheel escaped the selected window") })
    #expect(!sent)
  }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["RECORTE_CHECK_SCROLL_WINDOW"] == "1"))
@MainActor func liveWheelRecipientIgnoresBorderButRejectsCoveringPanel() async throws {
  let screen = try #require(NSScreen.main)
  let frame = CGRect(
    x: screen.visibleFrame.midX - 160, y: screen.visibleFrame.midY - 110, width: 320, height: 220)
  let top = try #require(NSScreen.screens.first).frame.maxY
  let point = CGPoint(x: frame.midX, y: top - frame.midY)
  let sample = NSPanel(
    contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  sample.animationBehavior = .none
  sample.isReleasedWhenClosed = false
  sample.level = .normal
  sample.contentView = NSScrollView(frame: CGRect(origin: .zero, size: frame.size))
  sample.orderFrontRegardless()
  defer { sample.close() }
  let session = ScrollSession()
  defer { session.close() }
  session.rect = CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
  session.openBar(screen)
  try await Task.sleep(for: .milliseconds(200))
  let target = ScrollTarget(pid: getpid(), window: CGWindowID(sample.windowNumber))
  #expect(ScrollTarget.recipient(at: point) == target)
  #expect(ScrollTarget.at(point) == nil)
  let controls = try #require(session.panel)
  controls.setFrameOrigin(
    CGPoint(x: frame.midX - controls.frame.width / 2, y: frame.midY - controls.frame.height / 2))
  try await Task.sleep(for: .milliseconds(150))
  #expect(ScrollTarget.recipient(at: point) == nil)
}

@Test(arguments: [1, 2], [false, true])
@MainActor func automaticScrollContinuesAndExportsOnce(scale: Int, jump: Bool) async throws {
  let width = 240 * scale
  let height = 160 * scale
  let end = (jump ? 189 : 137) * scale
  let context = try #require(
    CGContext(
      data: nil, width: width, height: height + end, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  for y in 0..<(height + end) {
    context.setFillColor(gray: CGFloat(y * 73 % 139) / 140, alpha: 1)
    context.fill(CGRect(x: 0, y: y, width: 40 + y * 37 % (width - 40), height: 1))
  }
  let page = try #require(context.makeImage())
  let overlay = try #require(
    CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  overlay.draw(page, in: CGRect(x: 0, y: 38 * scale - end, width: width, height: height + end))
  overlay.setFillColor(gray: 1, alpha: 1)
  overlay.fill(CGRect(x: width - 10 * scale, y: height / 2, width: 10 * scale, height: height / 2))
  let movingThumb = try #require(overlay.makeImage())
  let lastFrame = try #require(page.cropping(to: CGRect(x: 0, y: end, width: width, height: height)))
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: width - 10 * scale, y: 0, width: 10 * scale, height: 100 * scale))
  let thumb = try #require(
    context.makeImage()?.cropping(to: CGRect(x: 0, y: end, width: width, height: height)))
  var bottomReads = 0
  let session = ScrollSession()
  defer { session.close() }
  session.rect = CGRect(x: 0, y: 0, width: 240, height: 160)
  session.scale = CGFloat(scale)
  session.speed = 2  // Exercise Normal speed, including oversized jumps and delayed movement.
  session.authorizeAuto = { true }
  session.targetAt = { _ in ScrollTarget(pid: 123, window: 456) }
  var offset = 0
  var delayed = 0
  var wheels = [Int32]()
  var results = [Data]()
  session.onCapture = { results.append($0) }
  session.postWheel = { _, _, delta, _ in
    wheels.append(delta)
    if jump && wheels.count == 1 {
      // Scroll snapping leaves less than the minimum overlap.
      offset = 150 * scale
    } else if offset != 38 * scale || delayed >= 9 {
      offset = min(end, offset - Int(delta) * scale)
    }
    return true
  }
  session.request = { done in
    // The lazy section moves just as the apparent end is being confirmed.
    if offset == 38 * scale {
      if delayed == 9 { offset += 38 * scale }
      delayed += 1
    }
    if !jump && offset == 38 * scale {
      done(movingThumb)
    } else if offset == end {
      bottomReads += 1
      // End probes can reveal a transient scrollbar without moving the page.
      done(bottomReads == 1 || bottomReads.isMultiple(of: 3) ? lastFrame : thumb)
    } else {
      done(page.cropping(to: CGRect(x: 0, y: offset, width: width, height: height)))
    }
  }
  try #require(session.armSuggestedScroll(at: CGPoint(x: 80, y: 60)))
  for _ in 0..<32 where !session.closed {
    session.tick()
    for _ in 0..<150 where session.working { try await Task.sleep(for: .milliseconds(2)) }
  }
  if jump {
    #expect(wheels.contains { $0 > 0 })
    #expect(wheels.last.map { $0 < 0 && $0 > -38 } == true)
  }
  #expect(offset == end)
  #expect(session.closed && results.count == 1)
  #expect(session.metadata?.rows.count == page.height)
  #expect(results.first == page.pngData())
}

@Test func recoveredEndNeedsConfirmedProgressAndFreshForwardProbes() {
  for moved in [true, false] {
    var driver = AutomaticScroll()
    if moved { #expect(driver.sample(.added) == .advance) }
    _ = driver.forwardStep(-40)
    for _ in 0..<2 { #expect(driver.sample(.uncertain) == .wait) }
    #expect(driver.sample(.uncertain) == .backtrack)
    for read in 1...8 {
      let action = driver.sample(.noMovement)
      if read == 3 || read == 6 {
        #expect(action == .advance)
        _ = driver.forwardStep(-40)
      } else {
        #expect(action == .wait)
      }
    }
    #expect(driver.sample(.noMovement) == (moved ? .finish : .realign))
  }
}
