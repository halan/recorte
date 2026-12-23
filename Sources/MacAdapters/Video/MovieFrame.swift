import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import VideoStudio

extension RenderSettings {
  /// A single transparent matte keeps corners and shadows stationary during camera moves.
  func writeFrame(beside output: URL, pixels: CGSize) throws -> URL? {
    guard background, (cornerRadius ?? 0) > 0 || shadow == true else { return nil }
    let size = frameSize(pixels: pixels)
    let w = Int(size.width) + 2 * padding
    let h = Int(size.height) + 2 * padding
    guard let rgb = Int(color, radix: 16),
      let ctx = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    let rect = CGRect(x: 0, y: 0, width: w, height: h)
    ctx.setFillColor(
      red: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
      blue: CGFloat(rgb & 255) / 255, alpha: 1)
    ctx.fill(rect)
    let radius = CGFloat(cornerRadius ?? 0)
    let inner = rect.insetBy(dx: CGFloat(padding), dy: CGFloat(padding))
    let cut = CGPath(roundedRect: inner, cornerWidth: radius, cornerHeight: radius, transform: nil)
    if shadow == true {
      ctx.saveGState()
      ctx.setShadow(
        offset: CGSize(width: 0, height: -6), blur: 14, color: CGColor(gray: 0, alpha: 0.35))
      ctx.addPath(cut)
      ctx.fillPath()
      ctx.restoreGState()
    }
    ctx.setBlendMode(.clear)
    ctx.addPath(cut)
    ctx.fillPath()
    let url = output.appendingPathExtension("png")
    guard let image = ctx.makeImage(),
      let destination = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
      try? FileManager.default.removeItem(at: url)
      throw CocoaError(.fileWriteUnknown)
    }
    return url
  }
}
