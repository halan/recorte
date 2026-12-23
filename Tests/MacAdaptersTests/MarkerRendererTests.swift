import CoreGraphics
import MacAdapters
import Testing

struct MarkerRendererTests {
  @Test(arguments: [true, false])
  func keepsGlyphContrastAndDoesNotChangeTheMargins(dark: Bool) throws {
    let context = try #require(
      CGContext(
        data: nil, width: 160, height: 80, bitsPerComponent: 8,
        bytesPerRow: 640, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let background = dark ? 0 : 255
    let text = 255 - background
    context.setFillColor(gray: dark ? 0 : 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 160, height: 80))
    context.setFillColor(gray: dark ? 1 : 0, alpha: 1)
    context.fill(CGRect(x: 80, y: 32, width: 3, height: 16))
    let original = try #require(context.makeImage())
    let detected = MarkerRenderer.isDark(
      original, at: CGPoint(x: 40, y: 20), size: CGSize(width: 80, height: 40))
    #expect(detected == dark)
    MarkerRenderer.draw(
      in: context, color: CGColor(red: 1, green: 0.88, blue: 0.02, alpha: 1),
      dark: detected, regions: [CGRect(x: 28, y: 30, width: 106, height: 20)], points: [], width: 3,
      weight: 1)
    let data = try #require(context.data).assumingMemoryBound(to: UInt8.self)
    func pixel(_ x: Int) -> [Int] {
      (0..<3).map { Int(data[640 * 40 + 4 * x + $0]) }
    }
    #expect(pixel(10) == [background, background, background])
    #expect(pixel(81) == [text, text, text])
    #expect(pixel(70)[0] - pixel(70)[2] > 80)
  }
}
