import CoreGraphics

package func quarterTurn(_ image: CGImage, clockwise: Bool) -> CGImage? {
  let w = image.height
  let h = image.width
  guard
    let c = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  else { return nil }
  c.translateBy(x: clockwise ? 0 : CGFloat(w), y: clockwise ? CGFloat(h) : 0)
  c.rotate(by: clockwise ? -.pi / 2 : .pi / 2)
  c.interpolationQuality = .none
  c.draw(image, in: CGRect(x: 0, y: 0, width: h, height: w))
  return c.makeImage()
}

package func compositePixels(_ imgs: [CGImage], vertical: Bool, overlap: Int = 0, padding: Int = 0)
  -> CGImage?
{
  guard !imgs.isEmpty, overlap >= 0, (0...32_500_000).contains(padding),
    imgs.allSatisfy({ (vertical ? $0.height : $0.width) > overlap })
  else { return nil }
  let widths = imgs.map { $0.width }
  let heights = imgs.map { $0.height }
  let cut = overlap * (imgs.count - 1)
  let w = (vertical ? widths.max()! : widths.reduce(0, +) - cut) + padding * 2
  let h = (vertical ? heights.reduce(0, +) - cut : heights.max()!) + padding * 2
  guard w <= 65_000_000 / h,
    let ctx = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  else { return nil }
  if padding > 0 {
    let colors = [
      CGColor(red: 0.24, green: 0.16, blue: 0.52, alpha: 1),
      CGColor(red: 0.12, green: 0.69, blue: 0.91, alpha: 1),
    ]
    let g = CGGradient(
      colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: w, y: h), options: [])
  }
  var cursor = padding
  for img in imgs {
    ctx.draw(
      img,
      in: CGRect(
        x: vertical ? (w - img.width) / 2 : cursor,
        y: vertical ? h - cursor - img.height : (h - img.height) / 2, width: img.width,
        height: img.height))
    cursor += (vertical ? img.height : img.width) - overlap
  }
  return ctx.makeImage()
}
