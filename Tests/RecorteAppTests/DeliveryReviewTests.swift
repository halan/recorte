import AppKit
import Capture
import Privacy
import SwiftUI
import Testing

@testable import RecorteApp

private func pixels(_ scale: Int = 1) throws -> CGImage {
  let context = try #require(
    CGContext(
      data: nil, width: 160 * scale, height: 120 * scale, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  context.setFillColor(gray: 1, alpha: 1)
  context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
  return try #require(context.makeImage())
}

@Test @MainActor func reviewOnFinishIsVerticalAndOnlyForThisSession() {
  let session = ScrollSession()
  #expect(!session.reviewOnFinish)
  session.reviewOnFinish = true
  session.toggleDirection()
  #expect(session.sideways && !session.reviewOnFinish)
  session.toggleDirection()
  #expect(!session.sideways && !session.reviewOnFinish)
  session.reviewOnFinish = true
  #expect(!ScrollSession().reviewOnFinish)
}

@Test @MainActor func failedFinalSampleNeedsConsentEvenWithReviewEnabled() throws {
  let session = ScrollSession()
  let frame = try pixels()
  var document = session.document
  let status = document.append(frame, alignment: nil)
  session.accept(status, document, image: frame, thumbnail: frame)
  session.reviewOnFinish = true
  session.onCapture = { _ in Issue.record("Unexpected delivery before review") }
  session.accept(.failed, document, image: nil, thumbnail: nil)
  session.finish()
  #expect(session.partial && session.reviewRequested && session.reviewWindow == nil)
  session.close()
}

@Test @MainActor func revocationPreventsSamplingAndDelivery() {
  for action in 0...2 {
    let session = ScrollSession()
    session.count = 3
    session.screenStillAllowed = { false }
    session.request = { _ in Issue.record("Unexpected sample") }
    session.onCapture = { _ in Issue.record("Unexpected delivery") }
    session.authorizeAuto = {
      Issue.record("Unexpected authorization")
      return true
    }
    if action == 0 { session.tick() }
    if action == 1 { session.finish() }
    if action == 2 { session.toggleAuto() }
    #expect(session.closed && !session.automatic)
  }
}

@Test @MainActor func freshDenialCancelsPreparedOutputs() async throws {
  var allowed = true
  let screen = ScreenCapturePermission(preflight: { allowed })
  let image = try pixels()
  let review = PrivateAreaReview(image, scale: 1, confirmAccess: screen.allowsDelivery) { _ in
    Issue.record("A stale grant allowed a copy")
    return true
  }
  #expect(screen.ensureAccess())
  review.inspect()
  #expect(review.proof != nil)
  allowed = false
  #expect(!review.copyReviewed() && review.source == nil && review.proof == nil)
  let session = ScrollSession()
  var document = session.document
  let status = document.append(image, alignment: nil)
  session.accept(status, document, image: image, thumbnail: image)
  session.screenStillAllowed = { true }
  session.confirmAccess = screen.allowsDelivery
  session.onCapture = { _ in Issue.record("A stale grant allowed scroll delivery") }
  session.finish()
  for _ in 0..<100 where !session.closed { try await Task.sleep(for: .milliseconds(10)) }
  #expect(session.closed && session.metadata == nil)
}

@Test(arguments: [1, 2]) @MainActor func privateCopyUsesOnlyTheInspectedBytes(scale: Int) throws {
  var written = [Data]()
  let review = PrivateAreaReview(
    try pixels(scale), scale: CGFloat(scale),
    write: {
      written.append($0)
      return true
    })
  let size = CGSize(width: 320, height: 240)
  review.add(CGRect(x: 96, y: 60, width: -56, height: -40), in: size)
  #expect(!review.copyReviewed() && written.isEmpty)
  review.inspect()
  let first = try #require(review.proof)
  let bitmap = try #require(NSBitmapImageRep(data: first.data))
  #expect(bitmap.pixelsWide == 160 * scale && bitmap.pixelsHigh == 120 * scale)
  for (x, y, hidden) in [
    (20, 10, true), (47, 29, true), (19, 10, false), (48, 30, false), (20, 100, false),
  ] {
    let color = try #require(
      bitmap.colorAt(x: x * scale, y: y * scale)?.usingColorSpace(.deviceRGB))
    #expect(color.alphaComponent == 1 && (color.brightnessComponent < 0.01) == hidden)
  }
  review.undo()
  #expect(review.masks.count == 1)
  review.back()
  #expect(!review.copyReviewed())
  review.add(CGRect(x: 0, y: 0, width: 14, height: 14), in: size)
  review.undo()
  #expect(review.masks.count == 1)
  review.toggle(try #require(review.masks.first?.id))
  review.inspect()
  let approved = try #require(review.proof?.data)
  #expect(first.data != approved && written.isEmpty)
  #expect(review.copyReviewed())
  #expect(!review.copyReviewed())
  #expect(written == [approved] && review.source == nil && review.proof == nil)
}

private struct TestScanner: PrivacyScanning {
  func scan(_ source: CGImage, rules: PrivacyRules) -> ScanResult {
    ScanResult(
      findings: [Finding(category: "Email", rect: CGRect(x: 8, y: 10, width: 80, height: 20))],
      incomplete: true)
  }
}

@Test @MainActor func privateScanHonorsOptOutAndDiscard() async throws {
  for enabled in [false, true] {
    let review = PrivateAreaReview(
      try pixels(), scale: 1,
      write: { _ in
        Issue.record("Unexpected copy")
        return false
      })
    review.scan(ifEnabled: enabled, rules: PrivacyRules(), scanner: TestScanner())
    #expect(review.scanning == enabled)
    if enabled {
      review.inspect()
      #expect(review.proof == nil)
    }
    review.discard()
    try await Task.sleep(for: .milliseconds(40))
    review.inspect()
    #expect(review.source == nil && !review.copyReviewed() && review.masks.isEmpty)
  }
}

@Test @MainActor func privateScanCanBeCorrectedAfterIncompleteDetection() async throws {
  let review = PrivateAreaReview(try pixels(), scale: 1, write: { _ in false })
  review.scan(ifEnabled: true, rules: PrivacyRules(), scanner: TestScanner())
  for _ in 0..<100 where review.scanning { try await Task.sleep(for: .milliseconds(10)) }
  #expect(review.incomplete && review.editable)
  let mask = try #require(review.masks.first)
  review.toggle(mask.id)
  #expect(review.masks.first?.selected == false)
  review.undo()
  #expect(review.masks.first?.selected == true)
  review.inspect()
  #expect(!review.copyReviewed() && review.failed && review.proof != nil)
  review.discard()
  #expect(!review.copyReviewed())
}

@Test @MainActor func renderReviewControls() throws {
  guard let path = ProcessInfo.processInfo.environment["RECORTE_RENDER_COMPONENTS"] else { return }
  try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
  func render<V: View>(_ view: V, _ name: String) throws {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    let bytes = try #require(renderer.cgImage?.pngData(scale: 2))
    try bytes.write(to: URL(fileURLWithPath: path).appendingPathComponent(name + ".png"))
  }
  let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("docs/screenshots")
  let data = try Data(contentsOf: folder.appendingPathComponent("message-output.png"))
  let session = ScrollSession()
  session.thumb = NSImage(data: data)
  session.count = 3
  session.height = 1391
  session.message = L("Scroll down inside the selection.")
  session.reviewOnFinish = true
  let bar = ScrollControls(session: session, interactiveMenu: false).environment(
    \.tracksGuideTargets, false
  ).environment(\.locale, Locale(identifier: "en_US"))
  try render(bar, "scroll-controls")
  session.authorizeAuto = { false }
  session.targetAt = { _ in ScrollTarget(pid: 42, window: 12) }
  session.toggleAuto()
  try render(bar, "scroll-manual")
  let activity = try Data(contentsOf: folder.appendingPathComponent("activity.png"))
  let image = try #require(NSBitmapImageRep(data: activity)?.cgImage)
  let review = PrivateAreaReview(image, scale: 2)
  review.add(CGRect(x: 37, y: 43, width: 8, height: 10), in: CGSize(width: 100, height: 100))
  let view = PrivateAreaView(review: review, keyboardFocus: false) {}
  try render(view.frame(width: 880, height: 520).background(Color.white), "private-area")
  review.inspect()
  try render(view.frame(width: 620, height: 420).background(Color.white), "private-proof")
}

@Test @MainActor func suggestedScrollClickRequestsAutomaticCapture() async throws {
  let defaults = UserDefaults.standard
  let prior = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
  defer { defaults.setVolatileDomain(prior, forName: UserDefaults.argumentDomain) }
  var prefs = prior
  prefs["scrollSnap"] = true
  defaults.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
  let view = RegionView(frame: CGRect(x: 0, y: 0, width: 640, height: 480))
  let body = CGRect(x: 40, y: 40, width: 560, height: 300)
  let point = CGPoint(x: 94, y: 120)
  view.scrolling = true
  view.smartEnabled = true
  view.snapshot = try pixels(4)
  view.smart.lookup = { _ in [body] }
  defer { view.smart.clear(reset: true) }
  view.hover(at: point)
  for _ in 0..<100 where view.highlighted != body {
    try await Task.sleep(for: .milliseconds(10))
  }
  try #require(view.highlighted == body)
  // Direct mouseDown calls bypass WindowServer. The live panel must also own
  // the pixels inside the suggestion or a browser underneath gets the click.
  let rep = try #require(
    NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 640, pixelsHigh: 480, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0))
  let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = context
  context.cgContext.clear(view.bounds)
  view.drawRegion()
  NSGraphicsContext.restoreGraphicsState()
  let alpha = try #require(rep.colorAt(x: 200, y: 240)).alphaComponent
  #expect(alpha > 0 && alpha < 0.025)
  if let folder = ProcessInfo.processInfo.environment["RECORTE_RENDER_COMPONENTS"] {
    try renderScrollSuggestion(view, body, folder)
  }
  if ProcessInfo.processInfo.environment["RECORTE_CHECK_SCROLL_WINDOW"] == "1" {
    try await verifyLiveSuggestion(view, point: point)
  }
  var automatic: CGRect?
  var manual: CGRect?
  view.startScroll = { automatic = $0 }
  view.finish = { manual = $0 }
  func mouse(_ type: NSEvent.EventType, _ p: CGPoint) -> NSEvent {
    NSEvent.mouseEvent(
      with: type, location: p, modifierFlags: [], timestamp: 0, windowNumber: 0,
      context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
  }
  view.mouseDown(with: mouse(.leftMouseDown, point))
  view.mouseUp(with: mouse(.leftMouseUp, point))
  #expect(automatic == body && manual == nil)
  automatic = nil
  view.mouseDown(with: mouse(.leftMouseDown, point))
  view.mouseUp(with: mouse(.leftMouseUp, CGPoint(x: 300, y: 300)))
  #expect(automatic == nil && manual != nil)
}

@Test @MainActor func scrollSuggestionChecksPermissionsBeforeSampling() {
  for screen in [false, true] {
    let session = ScrollSession()
    session.rect = CGRect(x: 0, y: 0, width: 320, height: 240)
    var order = [String]()
    session.ensureScreenAccess = {
      order.append("screen"); return screen
    }
    session.authorizeAuto = {
      order.append("accessibility"); return false
    }
    session.showScrollingGuide = { _ in order.append("guide") }
    session.onClose = { order.append("closed") }
    session.targetAt = { _ in
      Issue.record("Unexpected target lookup"); return nil
    }
    session.request = { _ in Issue.record("Unexpected screen read") }
    #expect(!session.armSuggestedScroll(at: CGPoint(x: 50, y: 100)))
    session.tick()
    #expect(session.closed && !session.automatic)
    #expect(order == (screen ? ["screen", "accessibility", "closed", "guide"] : ["screen", "closed"]))
  }
}

@Test(arguments: ["ready", "changed", "failed", "closed", "revoked", "accessibilityRevoked"])
@MainActor func scrollSuggestionWaitsForFirstFrame(scenario: String) async throws {
  let session = ScrollSession()
  defer { session.close() }
  session.rect = CGRect(x: -500, y: 30, width: 320, height: 240)
  let point = CGPoint(x: -445, y: 110)
  let frame = try pixels(2)
  let target = ScrollTarget(pid: 123, window: 456)
  var current = target
  var events = [CGPoint]()
  var handler: ((CGImage?) -> Void)?
  session.authorizeAuto = { true }
  session.targetAt = { p in p == point ? current : nil }
  session.request = { handler = $0 }
  session.postWheel = { destination, p, delta, sideways in
    #expect(destination == target && delta < 0 && !sideways)
    events.append(p)
    return true
  }
  try #require(session.armSuggestedScroll(at: point))
  session.tick()
  #expect(events.isEmpty && session.count == 0)
  if scenario == "changed" { current = ScrollTarget(pid: 123, window: 789) }
  if scenario == "closed" { session.close() }
  if scenario == "revoked" { session.screenStillAllowed = { false } }
  if scenario == "accessibilityRevoked" { session.authorizeAuto = { false } }
  let deliver = try #require(handler)
  deliver(scenario == "failed" ? nil : frame)
  for _ in 0..<100 where session.working {
    try await Task.sleep(for: .milliseconds(10))
  }
  #expect(!session.working)
  #expect(events == (scenario == "ready" ? [point] : []))
  #expect(session.count == (["ready", "accessibilityRevoked"].contains(scenario) ? 1 : 0))
  #expect(session.needsAccessibility == (scenario == "accessibilityRevoked"))
  #expect(session.automatic == (scenario == "ready"))
}

@Test @MainActor func suggestedScrollUsesBottomEdgeThenResetsForToolbar() {
  let session = ScrollSession()
  defer { session.close() }
  session.rect = CGRect(x: -500, y: -250, width: 320, height: 240)
  let target = ScrollTarget(pid: 123, window: 456)
  var lookups = [CGPoint]()
  session.authorizeAuto = { true }
  session.targetAt = {
    lookups.append($0); return target
  }
  session.postWheel = { _, _, _, _ in true }
  #expect(session.armSuggestedScroll(at: CGPoint(x: -450, y: -10)))
  #expect(lookups == [CGPoint(x: -450, y: -10.5)])
  session.count = 1
  session.toggleAuto()
  session.toggleAuto()
  #expect(lookups.last == CGPoint(x: -340, y: -130))
}

@Test @MainActor func missingScrollTargetLeavesManualSelectionOpen() {
  let session = ScrollSession()
  defer { session.close() }
  session.rect = CGRect(x: 0, y: 0, width: 320, height: 240)
  session.authorizeAuto = { true }
  session.targetAt = { _ in nil }
  session.postWheel = { _, _, _, _ in
    Issue.record("Unexpected scroll"); return false
  }
  #expect(session.armSuggestedScroll(at: CGPoint(x: 45, y: 50)))
  #expect(!session.closed && !session.automatic)
}

@MainActor private func verifyLiveSuggestion(_ view: RegionView, point: CGPoint) async throws {
  let panel = RegionWindow(
    contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered, defer: false)
  panel.isReleasedWhenClosed = false
  panel.animationBehavior = .none
  panel.isOpaque = false
  panel.backgroundColor = .clear
  panel.hasShadow = false
  panel.level = .statusBar
  panel.contentView = view
  panel.center()
  panel.orderFrontRegardless()
  defer {
    panel.orderOut(nil)
    panel.contentView = nil
    panel.close()
  }
  panel.display()
  try await Task.sleep(for: .milliseconds(150))
  try #require(view.highlighted?.contains(point) == true)
  let target = try #require(view.highlighted)
  var probes = [CGPoint(x: 20, y: 20), point, CGPoint(x: target.midX, y: target.midY)]
  for x in [target.minX + 5, target.maxX - 5] {
    for y in [target.minY + 5, target.maxY - 5] {
      probes.append(CGPoint(x: x, y: y))
    }
  }
  for p in probes {
    let recipient = NSWindow.windowNumber(
      at: panel.convertPoint(toScreen: p), belowWindowWithWindowNumber: 0)
    #expect(recipient == panel.windowNumber, "Click at \(p) must reach the picker")
  }
}

@MainActor private func renderScrollSuggestion(_ view: RegionView, _ body: CGRect, _ folder: String) throws {
  let url = URL(fileURLWithPath: folder, isDirectory: true)
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  let image = try #require(
    NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 960, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0))
  let context = try #require(NSGraphicsContext(bitmapImageRep: image))
  NSGraphicsContext.saveGraphicsState()
  defer { NSGraphicsContext.restoreGraphicsState() }
  NSGraphicsContext.current = context
  context.cgContext.scaleBy(x: 2, y: 2)
  NSColor(white: 0.95, alpha: 1).setFill()
  view.bounds.fill()
  NSColor.white.setFill()
  body.fill()
  func text(_ label: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor) {
    (label as NSString).draw(
      at: CGPoint(x: x, y: y),
      withAttributes: [
        .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color,
      ])
  }
  text("Project activity", x: 40, y: 382, size: 23, color: .black)
  for (index, title) in [
    "Updated the landing page", "Published release notes", "Reviewed navigation", "Added keyboard shortcuts",
    "Approved new icons", "Updated the roadmap",
  ].enumerated() {
    let y = body.maxY - CGFloat(index + 1) * 50
    NSColor.systemBlue.setFill()
    NSBezierPath(ovalIn: CGRect(x: 62, y: y + 21, width: 8, height: 8)).fill()
    text(title, x: 84, y: y + 16, size: 15, color: .darkGray)
    text("\(index + 1)h ago", x: 514, y: y + 17, size: 13, color: .gray)
    NSColor(white: 0.91, alpha: 1).setFill()
    CGRect(x: 84, y: y, width: 490, height: 1).fill()
  }
  NSColor.lightGray.setFill()
  NSBezierPath(roundedRect: CGRect(x: 591, y: 242, width: 5, height: 94), xRadius: 2, yRadius: 2).fill()
  view.drawRegion()
  try #require(image.representation(using: .png, properties: [:])).write(
    to: url.appendingPathComponent("scroll-suggestion.png"))
}
