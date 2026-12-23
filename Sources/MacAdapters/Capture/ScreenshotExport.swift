import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Output preferences affect file writes only. Editors, privacy review and
/// clipboard transfers continue to use the original capture resolution.
package struct ScreenshotExport: Sendable {
  package let jpeg: Bool
  package let srgb: Bool
  package let oneX: Bool
  package let quality: Double
  package var fileExtension: String { jpeg ? "jpg" : "png" }
  package var type: UTType { jpeg ? .jpeg : .png }
  package init(defaults: UserDefaults = .standard) {
    jpeg = defaults.bool(forKey: "captureJPEG")
    srgb = defaults.bool(forKey: "exportSRGB")
    oneX = defaults.bool(forKey: "export1x")
    quality = min(1, max(0.2, defaults.object(forKey: "quality") as? Double ?? 0.9))
  }
  package func encode(_ source: CGImage, scale: CGFloat) throws -> Data {
    let factor = oneX && scale.isFinite && scale > 1 ? scale : 1
    var image = source
    if jpeg || srgb || factor > 1 {
      let w = max(1, Int((CGFloat(source.width) / factor).rounded()))
      let h = max(1, Int((CGFloat(source.height) / factor).rounded()))
      let space =
        (!srgb && source.colorSpace?.model == .rgb ? source.colorSpace : nil) ?? CGColorSpace(
          name: CGColorSpace.sRGB)!
      guard
        let ctx = CGContext(
          data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { throw CocoaError(.fileWriteUnknown) }
      let r = CGRect(x: 0, y: 0, width: w, height: h)
      if jpeg {
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(r)
      }
      ctx.interpolationQuality = .high
      ctx.draw(source, in: r)
      guard let result = ctx.makeImage() else { throw CocoaError(.fileWriteUnknown) }
      image = result
    }
    let bytes = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(bytes, type.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    let dpi = 72 * (oneX || !scale.isFinite || scale <= 0 ? 1 : scale)
    let options =
      [
        kCGImageDestinationLossyCompressionQuality: quality,
        kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi,
      ] as CFDictionary
    CGImageDestinationAddImage(destination, image, jpeg ? options : nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return bytes as Data
  }
  @discardableResult
  package func save(_ image: CGImage, scale: CGFloat, folder: URL, name: String) throws -> URL {
    try saveUniqueImage(
      encode(image, scale: scale), folder: folder, name: name, fileExtension: fileExtension)
  }
}
