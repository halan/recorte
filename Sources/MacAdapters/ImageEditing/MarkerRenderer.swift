import CoreGraphics
import Foundation

package enum MarkerRenderer {
  /// Sample the local background, including the area around a glyph under the pointer.
  package static func isDark(_ image: CGImage, at point: CGPoint, size: CGSize) -> Bool {
    guard size.width > 0, size.height > 0 else { return false }
    let sx = CGFloat(image.width) / size.width
    let sy = CGFloat(image.height) / size.height
    let sample = CGRect(
      x: (point.x - 12) * sx, y: (size.height - point.y - 8) * sy,
      width: 24 * sx, height: 16 * sy
    ).integral
    guard let region = image.cropping(to: sample),
      let buffer = CGContext(
        data: nil, width: 8, height: 6, bitsPerComponent: 8,
        bytesPerRow: 8, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue),
      let data = buffer.data
    else { return false }
    buffer.interpolationQuality = .medium
    buffer.draw(region, in: CGRect(x: 0, y: 0, width: 8, height: 6))
    let bytes = data.assumingMemoryBound(to: UInt8.self)
    return (0..<48).filter { bytes[$0] < 112 }.count > 24
  }

  /// Multiply keeps black glyphs black. Screen keeps light glyphs legible on dark backgrounds.
  package static func draw(
    in context: CGContext, color: CGColor, dark: Bool,
    regions: [CGRect], points: [CGPoint], width: CGFloat, weight: CGFloat
  ) {
    context.saveGState()
    defer { context.restoreGState() }
    context.setBlendMode(dark ? .screen : .multiply)
    context.setAlpha(dark ? 0.42 : 0.66)
    context.setFillColor(color)
    context.setStrokeColor(color)
    context.beginPath()
    if !regions.isEmpty {
      for rect in regions {
        let inset = max(1, rect.height * 0.10 * weight)
        let band = rect.insetBy(dx: -inset, dy: -inset)
        let radius = min(3, band.height * 0.12)
        context.addPath(
          CGPath(roundedRect: band, cornerWidth: radius, cornerHeight: radius, transform: nil))
      }
      context.fillPath()
    } else if let start = points.first, let end = points.last {
      let diameter = width * 6
      context.setLineWidth(diameter)
      context.setLineCap(.round)
      context.setLineJoin(.round)
      if points.allSatisfy({ $0 == start }) {
        context.fillEllipse(
          in: CGRect(origin: start, size: .zero).insetBy(dx: -diameter / 2, dy: -diameter / 2))
        return
      }
      context.move(to: start)
      if points.count > 2 {
        for index in 1..<(points.count - 1) {
          let p = points[index]
          let q = points[index + 1]
          context.addQuadCurve(to: CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2), control: p)
        }
      }
      context.addLine(to: end)
      context.strokePath()
    }
  }
}
