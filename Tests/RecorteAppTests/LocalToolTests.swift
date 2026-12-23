import AppKit
import ImageEditing
import Network
import Testing
@testable import RecorteApp

private func fixture(_ color: CGFloat = 0, clear: Bool = false) throws -> CGImage {
  let context = try #require(
    CGContext(
      data: nil, width: 80, height: 120, bitsPerComponent: 8,
      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  if !clear {
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 80, height: 120))
  }
  context.setFillColor(gray: color, alpha: 1)
  context.fill(CGRect(x: 12, y: 90, width: 24, height: 16))
  return try #require(context.makeImage())
}

@Test func pixelToolsPreserveTopLeftGeometryAndDetectEveryChangedPixel() throws {
  let tools = try #require(PixelTools(fixture()))
  let plain = try #require(PixelTools(fixture(1)))
  let box = tools.foreground(in: tools.bounds)
  #expect(box == CGRect(x: 12, y: 14, width: 24, height: 16))
  let sample = tools.inspect(CGPoint(x: 13, y: 15), selection: tools.bounds, scale: 2)
  #expect(sample.contains("#000000") && sample.contains("21.00:1") && sample.contains("40.0"))
  let css = tools.css(in: tools.bounds, scale: 2)
  #expect(css.contains("width: 12.0px;") && css.contains("height: 8.0px;"))
  #expect(css.contains("background: #000000FF;"))
  #expect(tools.diff(plain)?.changed == 384)
  #expect(tools.diff(tools)?.changed == 0)
  let patch = try #require(tools.repair(box))
  #expect(patch.width == 24 && patch.height == 16)
  #expect(NSBitmapImageRep(cgImage: patch).colorAt(x: 0, y: 0)!.brightnessComponent > 0.98)
  #expect(tools.repair(tools.bounds) == nil)
  let simple = try #require(tools.simplified(tools.bounds))
  #expect(try #require(PixelTools(simple)).diff(plain)?.changed == 384)
}

@Test @MainActor func projectRestoresPixelsAndMaskOwnership() throws {
  let image = NSImage(cgImage: try fixture(), size: CGSize(width: 40, height: 60))
  let canvas = Canvas(image)
  let mark = Mark(tool: .image, a: .zero, b: CGPoint(x: 20, y: 20), effect: image)
  canvas.marks = [mark, Mark(tool: .text, a: .zero, b: .zero, text: "Demo")]
  canvas.coverage.protect(CGRect(x: 0, y: 0, width: 1, height: 1), owner: mark.id)
  let project = try PropertyListDecoder().decode(
    ImageProject.self,
    from: PropertyListEncoder().encode(ImageProject(canvas)))
  #expect(project.source?.pixelScale == 2)
  #expect(project.marks.first?.id == mark.id)
  #expect(project.marks.first?.effect?.pixelScale == 2)
  #expect(project.marks.last?.text == "Demo")
  #expect(
    project.coverage.pending(covers: [], images: [mark.id: mark.extent], output: mark.extent).count == 1)
}

@Test @MainActor func spotlightAndTransparentEraserRenderAtBothScales() throws {
  for scale: CGFloat in [1, 2] {
    let image = try fixture(1)
    let canvas = Canvas(NSImage(cgImage: image, size: image.pointSize(at: scale)))
    canvas.marks = [Mark(tool: .spotlight, a: CGPoint(x: 10, y: 10), b: CGPoint(x: 35, y: 35))]
    let canvasData = try #require(canvas.png())
    let output = try #require(NSBitmapImageRep(data: canvasData))
    #expect(output.colorAt(x: 2, y: 2)!.brightnessComponent < 0.6)
    #expect(output.colorAt(x: Int(20 * scale), y: 120 - Int(20 * scale))!.brightnessComponent > 0.95)
    let clear = try fixture(clear: true)
    let tools = try #require(PixelTools(clear))
    let input = Canvas(NSImage(cgImage: clear, size: clear.pointSize(at: scale)))
    let patch = try #require(tools.repair(tools.foreground(in: tools.bounds)))
    input.marks = [
      Mark(
        tool: .image, a: CGPoint(x: 12 / scale, y: 90 / scale),
        b: CGPoint(x: 36 / scale, y: 106 / scale), effect: NSImage(cgImage: patch, size: .zero),
        replacesPixels: true)
    ]
    let inputData = try #require(input.png())
    let rep = try #require(NSBitmapImageRep(data: inputData))
    #expect(rep.colorAt(x: 18, y: 18)!.alphaComponent == 0)
  }
}

@Test func batchKeepsPortraitWidthAndNeverOverwritesSources() throws {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: dir) }
  let url = dir.appendingPathComponent("portrait.png")
  let png = try #require(fixture().pngData())
  try png.write(to: url)
  let style = BatchStyle(width: 40, padding: 0, palette: 5, radius: 0)
  let result = try style.export([url, url], to: dir)
  let rep = try #require(
    NSBitmapImageRep(data: Data(contentsOf: result.appendingPathComponent("2-portrait.png"))))
  #expect(rep.pixelsWide == 40 && rep.pixelsHigh == 60)
  #expect(try Data(contentsOf: url) == png)
  #expect(throws: (any Error).self) {
    try style.export([url, dir.appendingPathComponent("missing")], to: dir)
  }
  #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).count == 2)
}

@Test @MainActor func workflowSkipsOutsidePausedAndStaleFrames() throws {
  let model = RegionMonitor(workflow: true)
  let box = CGRect(x: -160, y: 50, width: 80, height: 120)
  let point = CGPoint(x: -120, y: 110)
  model.current = try fixture()
  model.record(point: .zero, in: box)
  model.record(point: point, in: box)
  model.paused = true
  model.record(point: point, in: box)
  model.paused = false
  model.record(point: point, in: box)
  #expect(model.steps.count == 1)
  #expect(model.steps.first?.point == CGPoint(x: 0.5, y: 0.5))
  let dir = try WorkflowStep.export(model.steps, to: FileManager.default.temporaryDirectory)
  defer { try? FileManager.default.removeItem(at: dir) }
  let markdown = try String(contentsOf: dir.appendingPathComponent("README.md"), encoding: .utf8)
  #expect(markdown.contains("(step-1.png)"))
  let rep = try #require(NSBitmapImageRep(data: Data(contentsOf: dir.appendingPathComponent("step-1.png"))))
  #expect(rep.colorAt(x: 48, y: 60)!.greenComponent < 0.5)
}

@Test func expiringLinksRejectOtherPathsMethodsAndSubnets() {
  let grant = LinkGrant(deadline: .now.advanced(by: .seconds(300)))
  let request = Data("GET \(grant.path) HTTP/1.1\r\n\r\n".utf8)
  let png = Data([0, 1, 2])
  #expect(grant.reply(to: request, finished: false, png: png, now: grant.deadline) == .close)
  let partial = Data("GET \(grant.path) HTTP/1.1\r\n".utf8)
  #expect(grant.reply(to: partial, finished: false, png: png) == .receiveMore)
  #expect(grant.reply(to: partial, finished: true, png: png) == .close)
  let oversized = partial + Data(repeating: 65, count: LinkGrant.headerLimit) + Data("\r\n\r\n".utf8)
  #expect(grant.reply(to: oversized, finished: false, png: png) == .close)
  #expect(grant.reply(to: oversized.prefix(LinkGrant.headerLimit), finished: false, png: png) == .close)
  for line in ["GET / HTTP/1.1", "POST \(grant.path) HTTP/1.1"] {
    let invalid = Data("\(line)\r\n\r\n".utf8)
    #expect(grant.reply(to: invalid, finished: true, png: png) == .close)
  }
  let address = LocalEndpoint(address: IPv4Address("192.168.1.1")!, mask: Data([255, 255, 255, 0]))
  #expect(address.contains(IPv4Address("192.168.1.10")!))
  #expect(!address.contains(IPv4Address("192.168.2.10")!))
}

@Test func temporaryLinkReturnsExactPNGThroughConnectedSockets() throws {
  let grant = LinkGrant(deadline: .now.advanced(by: .seconds(300)))
  let png = try #require(fixture().pngData())
  var pair: [Int32] = [-1, -1]
  let result = socketpair(AF_UNIX, SOCK_STREAM, 0, &pair)
  try #require(result == 0)
  let client = FileHandle(fileDescriptor: pair[0])
  let server = FileHandle(fileDescriptor: pair[1])
  defer { try? client.close(); try? server.close() }

  let request = Data("GET \(grant.path) HTTP/1.1\r\nHost: localhost\r\n\r\n".utf8)
  try client.write(contentsOf: request)
  try #require(shutdown(pair[0], SHUT_WR) == 0)
  let received = try #require(try server.readToEnd())
  guard case .send(let response) = grant.reply(to: received, finished: true, png: png) else {
    Issue.record("The authorized request did not return a PNG")
    return
  }
  try server.write(contentsOf: response)
  try #require(shutdown(pair[1], SHUT_WR) == 0)
  let bytes = try #require(try client.readToEnd())
  let separator = try #require(bytes.range(of: Data("\r\n\r\n".utf8)))
  let headers = String(decoding: bytes[..<separator.lowerBound], as: UTF8.self).components(
    separatedBy: "\r\n")
  #expect(headers.first == "HTTP/1.1 200 OK")
  #expect(headers.contains("Content-Type: image/png"))
  #expect(headers.contains("Content-Length: \(png.count)"))
  #expect(headers.contains("Cache-Control: no-store"))
  #expect(headers.contains("Connection: close"))
  #expect(bytes[separator.upperBound...] == png)
}

@Test(
  .disabled(
    if: LoopbackProbe.shouldSkip,
    "The OS denied a separate TCP bind to 127.0.0.1. Run with RECORTE_REQUIRE_LOOPBACK=1 on a network-enabled Mac."
  ))
@MainActor func temporaryLinkServesOnlyTheExportOnLoopback() async throws {
  try #require(!LoopbackProbe.denied, "Local TCP permission is required for this run.")
  let server = TemporaryLink()
  defer { server.stop() }
  let png = try #require(fixture().pngData())
  try server.start(png, endpoint: LocalEndpoint(address: .loopback, mask: Data([255, 255, 255, 255])))
  for _ in 0..<100 where server.link.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
  try #require(!server.link.isEmpty, "Local link did not open. \(server.status)")
  let url = try #require(URL(string: server.link))
  let session = URLSession(configuration: .ephemeral)
  var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3)
  let (result, response) = try await session.data(for: request)
  #expect(result == png)
  #expect(response.mimeType == "image/png")
  request.url = url.deletingLastPathComponent()
  await #expect(throws: (any Error).self) { try await session.data(for: request) }
  server.stop()
  #expect(server.link.isEmpty)
  request.url = url
  await #expect(throws: (any Error).self) { try await session.data(for: request) }
}

@Test func bugReportUsesOnlyReviewedTextAndExport() throws {
  let data = try #require(fixture().pngData())
  let dir = try exportReport("Reproduce", data: data, to: FileManager.default.temporaryDirectory)
  defer { try? FileManager.default.removeItem(at: dir) }
  #expect(try Data(contentsOf: dir.appendingPathComponent("image.png")) == data)
  let report = try String(contentsOf: dir.appendingPathComponent("README.md"), encoding: .utf8)
  #expect(report == "Reproduce\n\n![Screenshot](image.png)\n")
}

@Test @MainActor func livePinRevocationPreservesThePausedFrame() throws {
  let monitor = RegionMonitor(workflow: false)
  var checks = 0
  monitor.ensureScreenAccess = {
    checks += 1; return false
  }
  let original = try fixture()
  monitor.current = original
  monitor.togglePause()
  #expect(monitor.paused && checks == 0)
  monitor.togglePause()
  #expect(monitor.paused && checks == 1 && monitor.current === original)
  monitor.ensureScreenAccess = { true }
  monitor.togglePause()
  #expect(!monitor.paused && monitor.current == nil)
}

@Test @MainActor func livePinCanResumeBeforeTheFirstFrame() {
  let model = RegionMonitor(workflow: false)
  #expect(!model.canTogglePause)
  model.paused = true
  #expect(model.canTogglePause)
  model.paused = false
  #expect(!model.canTogglePause)
  model.paused = true
  model.message = "Unavailable"
  #expect(!model.canTogglePause)
}
