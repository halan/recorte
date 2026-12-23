import Capture
import SwiftUI

extension CGImage {
  func pointSize(at scale: CGFloat) -> CGSize {
    let density = scale.isFinite && scale > 0 ? scale : 1
    return CGSize(width: CGFloat(width) / density, height: CGFloat(height) / density)
  }

  func pngData(scale: CGFloat = 1) -> Data? {
    let rep = NSBitmapImageRep(cgImage: self)
    rep.size = pointSize(at: scale)
    return rep.representation(using: .png, properties: [:])
  }
}

extension NSImage {
  /// PNG metadata may be absent or may already describe a Retina capture.
  /// Derive points from the raster once, never from a previously scaled size.
  convenience init?(captureData: Data, scale: CGFloat) {
    guard let bitmap = NSBitmapImageRep(data: captureData), let cg = bitmap.cgImage else {
      return nil
    }
    let points = cg.pointSize(at: scale)
    bitmap.size = points
    self.init(size: points)
    addRepresentation(bitmap)
  }

  var pixelScale: CGFloat {
    guard size.width > 0, size.width.isFinite else { return 1 }
    // AppKit snapshot representations may report logical points as pixels.
    let width =
      (representations.first as? NSBitmapImageRep)?.pixelsWide
      ?? cgImage(forProposedRect: nil, context: nil, hints: nil)?.width ?? 0
    return width > 0 ? CGFloat(width) / size.width : 1
  }
}

func compose(_ imgs: [CGImage], vertical: Bool, overlap: Int = 0, padding: Int = 0) -> NSImage? {
  compositePixels(imgs, vertical: vertical, overlap: overlap, padding: padding).map {
    NSImage(cgImage: $0, size: .zero)
  }
}
