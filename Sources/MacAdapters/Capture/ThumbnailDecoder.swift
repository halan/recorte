import Foundation
import ImageIO

/// Serialize decoding so a fast scroll does not inflate several large PNGs at once.
package actor ThumbnailDecoder {
  package init() {}

  package func decode(_ data: Data) -> CGImage? {
    guard !Task.isCancelled, let source = CGImageSourceCreateWithData(data as CFData, nil)
    else { return nil }
    let options =
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: 560,
      ] as CFDictionary
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
  }
}
