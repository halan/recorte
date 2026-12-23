import SwiftUI

struct Backdrop {
  var wallpaper: CGImage?
  var palette = 0
  var padding = 10.0
  var radius = 3.0
  var shadow = 45.0
  var alignment = 4
  static let colors: [(NSColor, NSColor)] = [
    (.systemIndigo, .systemCyan), (.systemPink, .systemOrange), (.systemTeal, .systemGreen),
    (.black, .black), (.white, .white), (.clear, .clear),
    (.systemPurple, .systemPink), (.systemBlue, .systemPurple), (.systemBlue, .systemTeal),
    (.systemMint, .systemYellow), (.systemOrange, .systemPink),
    (.systemPink, .systemCyan), (.lightGray, .white), (.systemTeal, .systemOrange),
    (.systemIndigo, .systemMint), (.black, .systemPurple),
    (.systemOrange, .systemBlue), (.systemPink, .systemBlue), (.systemPurple, .systemTeal),
    (.black, .systemRed), (.systemIndigo, .systemPink),
    (.systemYellow, .systemRed), (.systemBlue, .systemYellow),
    (.systemRed, .systemRed), (.systemOrange, .systemOrange), (.systemYellow, .systemYellow),
    (.systemGreen, .systemGreen), (.systemBlue, .systemBlue), (.systemPurple, .systemPurple),
  ]
  func render(_ image: CGImage) -> NSImage? {
    pixels(image).map { NSImage(cgImage: $0, size: .zero) }
  }
  func pixels(_ image: CGImage) -> CGImage? {
    let unit = CGFloat(min(image.width, image.height)) / 100
    let inset = Int((padding * unit).rounded())
    let w = image.width + 2 * inset
    let h = image.height + 2 * inset
    guard w * h <= 65_000_000,
      let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    drawBackground(c, frame: CGRect(x: 0, y: 0, width: w, height: h))
    let rect = CGRect(
      x: inset * (alignment % 3), y: inset * (2 - alignment / 3), width: image.width,
      height: image.height)
    drawContent(c, rect: rect) { c.draw(image, in: rect) }
    return c.makeImage()
  }
  func drawBackground(_ c: CGContext, frame: CGRect) {
    if let wallpaper {
      let size = CGSize(width: wallpaper.width, height: wallpaper.height)
      let scale = max(frame.width / size.width, frame.height / size.height)
      c.saveGState()
      c.clip(to: frame)
      c.draw(
        wallpaper,
        in: CGRect(
          x: frame.midX - size.width * scale / 2, y: frame.midY - size.height * scale / 2,
          width: size.width * scale, height: size.height * scale))
      c.restoreGState()
      return
    }
    let pair = Self.colors[palette]
    if let gradient = CGGradient(
      colorsSpace: CGColorSpaceCreateDeviceRGB(),
      colors: [pair.0.cgColor, pair.1.cgColor] as CFArray, locations: nil)
    {
      c.saveGState()
      c.clip(to: frame)
      c.drawLinearGradient(
        gradient, start: frame.origin, end: CGPoint(x: frame.maxX, y: frame.maxY), options: [])
      c.restoreGState()
    }
  }
  func drawContent(_ c: CGContext, rect: CGRect, paint: () -> Void) {
    let unit = min(rect.width, rect.height) / 100
    c.saveGState()
    if shadow > 0 {
      c.setShadow(
        offset: CGSize(width: 0, height: -2 * unit), blur: 5 * unit,
        color: NSColor.black.withAlphaComponent(shadow / 100).cgColor)
      c.beginTransparencyLayer(auxiliaryInfo: nil)
    }
    c.addPath(
      CGPath(
        roundedRect: rect, cornerWidth: radius * unit, cornerHeight: radius * unit, transform: nil))
    c.clip()
    paint()
    if shadow > 0 { c.endTransparencyLayer() }
    c.restoreGState()
  }
}
