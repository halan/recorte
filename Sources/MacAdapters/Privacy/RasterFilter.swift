import Accelerate
import CoreImage

/// Rectangles are integral source pixels with a bottom-left origin.
package enum RasterFilter {
  private static let context = CIContext(options: [.cacheIntermediates: false])

  package static func render(
    _ source: CGImage, pixelate: Bool, level: Double,
    in area: CGRect? = nil
  ) -> CGImage? {
    let input = CIImage(cgImage: source)
    let rect = area ?? input.extent
    guard level.isFinite, level > 0, !rect.isEmpty, input.extent.contains(rect) else { return nil }
    let effect = input.clampedToExtent().applyingFilter(
      pixelate ? "CIPixellate" : "CIGaussianBlur",
      parameters: [pixelate ? kCIInputScaleKey : kCIInputRadiusKey: level])
    return context.createCGImage(effect, from: rect)
      ?? rasterize(source, pixelate: pixelate, level: level, in: rect)
  }

  /// Some sessions cannot create a Core Image renderer. Work on just the
  /// requested tile plus the neighborhood needed by three box blur passes.
  static func rasterize(
    _ source: CGImage, pixelate: Bool, level: Double,
    in rect: CGRect
  ) -> CGImage? {
    let radius = max(1, Int(min(level, 512).rounded()))
    let padding = pixelate ? 0 : CGFloat(3 * radius)
    let frame = CGRect(x: 0, y: 0, width: source.width, height: source.height)
    let tile = CGRect(x: rect.minX, y: frame.height - rect.maxY, width: rect.width, height: rect.height)
    // Align in source coordinates so adjacent masks share the same blocks,
    // including partial blocks on the last row and column.
    let step = CGFloat(radius)
    let aligned = tile.applying(CGAffineTransform(scaleX: 1 / step, y: 1 / step)).integral
      .applying(CGAffineTransform(scaleX: step, y: step))
    let region = (pixelate ? aligned : tile.insetBy(dx: -padding, dy: -padding)).intersection(frame)
    guard let crop = source.cropping(to: region) else { return nil }

    func bitmap(_ width: Int, _ height: Int) -> CGContext? {
      CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
    let size = CGRect(origin: .zero, size: region.size)
    guard let output = bitmap(crop.width, crop.height) else { return nil }
    if pixelate {
      output.draw(crop, in: size)
      // The bitmap above always uses four 8-bit channels. Include row padding.
      let strideInPixels = output.bytesPerRow / MemoryLayout<SIMD4<UInt8>>.stride
      guard
        let pixels = output.data?.bindMemory(
          to: SIMD4<UInt8>.self,
          capacity: strideInPixels * crop.height)
      else { return nil }
      for y in stride(from: 0, to: crop.height, by: radius) {
        for x in stride(from: 0, to: crop.width, by: radius) {
          let rows = y..<min(y + radius, crop.height)
          let columns = x..<min(x + radius, crop.width)
          let count = rows.count * columns.count
          var sum = SIMD4<Int32>.zero
          for row in rows {
            let line = pixels.advanced(by: row * strideInPixels)
            for col in columns {
              sum &+= SIMD4<Int32>(truncatingIfNeeded: line[col])
            }
          }
          let average = SIMD4<UInt8>(truncatingIfNeeded: sum / Int32(count))
          for row in rows {
            let line = pixels.advanced(by: row * strideInPixels)
            for col in columns {
              line[col] = average
            }
          }
        }
      }
      return output.makeImage()?.cropping(to: tile.offsetBy(dx: -region.minX, dy: -region.minY))
    }

    guard let scratch = bitmap(crop.width, crop.height) else { return nil }
    scratch.draw(crop, in: size)
    func buffer(_ context: CGContext) -> vImage_Buffer {
      vImage_Buffer(
        data: context.data, height: vImagePixelCount(context.height),
        width: vImagePixelCount(context.width), rowBytes: context.bytesPerRow)
    }
    let kernel = UInt32(2 * radius + 1)
    return withExtendedLifetime(scratch) {
      var src = buffer(scratch), dst = buffer(output)
      for _ in 0..<3 {
        guard
          vImageBoxConvolve_ARGB8888(
            &src, &dst, nil, 0, 0, kernel, kernel, nil,
            vImage_Flags(kvImageEdgeExtend)) == kvImageNoError
        else { return nil }
        swap(&src, &dst)
      }
      return output.makeImage()?.cropping(to: tile.offsetBy(dx: -region.minX, dy: -region.minY))
    }
  }
}
