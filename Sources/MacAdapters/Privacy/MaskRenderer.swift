import CoreGraphics
import Privacy

package func maskedImage(_ source: CGImage, findings: [Finding], style: MaskStyle) -> CGImage? {
  let frame = CGRect(x: 0, y: 0, width: source.width, height: source.height)
  guard
    let context = CGContext(
      data: nil, width: source.width, height: source.height,
      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  else { return nil }
  context.draw(source, in: frame)
  let rects = findings.filter(\.selected).map(\.rect)
  if !rects.isEmpty {
    context.clip(to: rects)
    if style == .cover {
      context.setFillColor(gray: 0, alpha: 1)
      context.fill(frame)
    } else {
      guard let image = RasterFilter.render(source, pixelate: style != .blur, level: style == .blur ? 20 : 24)
      else { return nil }
      context.setBlendMode(.copy)
      context.draw(image, in: frame)
    }
  }
  return context.makeImage()
}
