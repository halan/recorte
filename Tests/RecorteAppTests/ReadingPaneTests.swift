import AppKit
import Capture
import Testing
@testable import RecorteApp

@Test(arguments: [1, 2], [1, 3])
@MainActor func readingPaneWithScrollbarAndReplyBar(scale: Int, multiplier: Int) async throws {
  let width = 582, height = 596, body = 512, end = 742
  func frame(_ position: Int, reference: Bool = false) throws -> CGImage {
    let height = reference ? body + end : height
    let footer = reference ? height : body
    let context = try #require(
      CGContext(
        data: nil, width: width * scale, height: height * scale, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ gray: CGFloat) {
      context.setFillColor(gray: gray, alpha: 1)
      context.fill(CGRect(x: x, y: height - y - h, width: w, height: h))
    }
    fill(0, 0, width, height, 1)
    for i in 0..<20 {
      let y = 30 + i * 62 - position
      fill(86, y, 168 + i * 49 % 232, 13, 0.16)
      fill(86, y + 19, 110 + i * 31 % 119, 6, 0.44)
    }
    fill(86, end + body - 4 - position, 75, 4, 0.2)
    // At 1× the shadow appears only after leaving the top of the page.
    for row in 1...5 where reference || position > 0 || scale == 2 {
      context.setFillColor(gray: 0, alpha: 0.05 / CGFloat(row))
      context.fill(CGRect(x: 0, y: height - footer + row - 1, width: width, height: 1))
    }
    if reference { return try #require(context.makeImage()) }
    fill(0, body, width, height - body, 1)
    fill(0, body, width, 1, 0.92)
    for x in [68, 182, 321] { fill(x, body + 21, 87, 22, 0.4) }
    fill(5, height - 10, width - 48, 9, 0.79)
    fill(width - 10, position * (height - 265) / end, 9, 265, 0.79)
    return try #require(context.makeImage())
  }
  let session = ScrollSession()
  defer { session.close() }
  session.rect = CGRect(x: 0, y: 0, width: width, height: height)
  session.scale = CGFloat(scale)
  session.authorizeAuto = { true }
  session.targetAt = { _ in ScrollTarget(pid: 123, window: 456) }
  var offset = 0
  var png: Data?
  session.onCapture = { png = $0 }
  session.postWheel = { _, _, delta, _ in
    #expect(delta < 0, "Crossing the shadow should not trigger a reverse step.")
    // Model a pane that ignores reverse steps during momentum.
    if delta < 0 { offset = min(end, offset - Int(delta) * multiplier) }
    return true
  }
  session.request = { done in done(try? frame(offset)) }
  try #require(session.armSuggestedScroll(at: CGPoint(x: 200, y: 180)))
  for _ in 0..<40 where session.automatic {
    session.tick()
    for _ in 0..<250 where session.working { try await Task.sleep(for: .milliseconds(4)) }
  }
  #expect(offset == end)
  #expect(session.closed && png != nil)
  #expect(session.height == (end + body) * scale)
  let data = try #require(png)
  let actual = try #require(NSBitmapImageRep(data: data)?.cgImage)
  let expected = try frame(0, reference: true)
  #expect(actual.width == expected.width && actual.height == expected.height)
  // Compare every body row, excluding only the moving scrollbar track.
  func pixels(_ image: CGImage) throws -> Data {
    let w = (width - 10) * scale
    let h = expected.height
    let context = try #require(
      CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return Data(bytes: try #require(context.data), count: w * h * 4)
  }
  let same = try pixels(actual) == pixels(expected)
  #expect(same, "Intermediate shadows must not repeat and the final stroke must be visible.")
}
