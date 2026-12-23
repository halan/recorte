import CoreGraphics
import Foundation

/// Top-left, premultiplied sRGB in source pixels. Keep sampling independent of view zoom.
package struct PixelTools {
  package let image: CGImage
  private let width, height: Int
  private let pixels: [UInt32]
  package var bounds: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }

  package init?(_ image: CGImage) {
    guard image.height > 0, image.width <= 65_000_000 / image.height else { return nil }
    self.image = image
    width = image.width
    height = image.height
    var buffer = [UInt32](repeating: 0, count: image.width * image.height)
    guard
      buffer.withUnsafeMutableBytes({ bytes in
        guard
          let context = CGContext(
            data: bytes.baseAddress, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: 4 * image.width,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
        else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return true
      })
    else { return nil }
    pixels = buffer
  }

  private func bitmap(_ values: [UInt32], _ box: CGRect) -> CGImage? {
    guard let provider = CGDataProvider(data: values.withUnsafeBytes { Data($0) } as CFData)
    else { return nil }
    return CGImage(
      width: Int(box.width), height: Int(box.height), bitsPerComponent: 8,
      bitsPerPixel: 32, bytesPerRow: Int(box.width) * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: [.byteOrder32Big, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)],
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
  }

  package func diff(_ other: PixelTools) -> (image: CGImage, changed: Int)? {
    guard bounds == other.bounds else { return nil }
    var result = pixels, count = 0
    for i in pixels.indices {
      if pixels[i] != other.pixels[i] {
        result[i] = 0xFF6400FF
        count += 1
      } else {
        result[i] = ((pixels[i] >> 2) & 0x003F3F3F) | 0xFF000000
      }
    }
    guard let image = bitmap(result, bounds) else { return nil }
    return (image, count)
  }

  private func sample(_ x: Int, _ y: Int) -> UInt32 {
    pixels[min(height - 1, max(0, y)) * width + min(width - 1, max(0, x))]
  }

  private func differs(_ a: UInt32, _ b: UInt32) -> Bool {
    for shift in [0, 8, 16, 24] {
      if abs(Int(a >> shift & 255) - Int(b >> shift & 255)) > 22 { return true }
    }
    return false
  }

  // Trim empty margins around a group of strokes against a flat surround.
  package func foreground(in selection: CGRect) -> CGRect {
    let box = selection.integral.intersection(bounds)
    guard !box.isEmpty else { return .zero }
    let bg = sample(Int(box.minX), Int(box.minY))
    var left = width, top = height, right = -1, bottom = -1
    for y in Int(box.minY)..<Int(box.maxY) {
      for x in Int(box.minX)..<Int(box.maxX) where differs(sample(x, y), bg) {
        left = min(left, x)
        right = max(right, x)
        top = min(top, y)
        bottom = max(bottom, y)
      }
    }
    guard right >= left else { return box }
    return CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
  }

  /// Recover faint antialiasing close to the detected strokes without pulling in
  /// unrelated low-contrast pixels across the entire selection (or changing CSS estimates).
  package func moveBounds(in selection: CGRect) -> CGRect {
    let box = foreground(in: selection)
    guard !box.isEmpty else { return box }
    let limit = selection.integral.intersection(bounds)
    let bg = sample(Int(limit.minX), Int(limit.minY))
    let search = box.insetBy(dx: -2, dy: -2).intersection(limit)
    var result = box
    for y in Int(search.minY)..<Int(search.maxY) {
      let inside = y >= Int(box.minY) && y < Int(box.maxY)
      func includeInk(_ range: Range<Int>) {
        for x in range where sample(x, y) != bg {
          result = result.union(CGRect(x: x, y: y, width: 1, height: 1))
        }
      }
      if inside {
        includeInk(Int(search.minX)..<Int(box.minX))
        includeInk(Int(box.maxX)..<Int(search.maxX))
      } else {
        includeInk(Int(search.minX)..<Int(search.maxX))
      }
    }
    return result
  }

  /// A few stray pixels on an otherwise solid surround should not become long streaks.
  private func solidSurround(_ box: CGRect) -> UInt32? {
    let l = Int(box.minX), r = Int(box.maxX), t = Int(box.minY), b = Int(box.maxY)
    var candidate: UInt32 = 0
    var votes = 0, count = 0
    func visitEdges(_ visit: (UInt32) -> Void) {
      for y in t..<b {
        if l > 0 { visit(sample(l - 1, y)) }
        if r < width { visit(sample(r, y)) }
      }
      for x in l..<r {
        if t > 0 { visit(sample(x, t - 1)) }
        if b < height { visit(sample(x, b)) }
      }
    }
    visitEdges { pixel in
      if votes == 0 { candidate = pixel }
      votes += pixel == candidate ? 1 : -1
      count += 1
    }
    guard votes > 0 else { return nil }
    var outliers = 0
    visitEdges { if $0 != candidate { outliers += 1 } }
    return outliers * 100 <= count * 3 ? candidate : nil
  }

  /// Inverse distance to the four adjacent edges. Never use the selected content as a donor.
  package func repair(_ selection: CGRect) -> CGImage? {
    let box = selection.integral.intersection(bounds)
    guard !box.isEmpty, box != bounds else { return nil }
    let l = Int(box.minX), r = Int(box.maxX), t = Int(box.minY), b = Int(box.maxY)
    if let background = solidSurround(box) {
      return bitmap([UInt32](repeating: background, count: (r - l) * (b - t)), box)
    }
    var output = [UInt32]()
    output.reserveCapacity((r - l) * (b - t))
    for y in t..<b {
      for x in l..<r {
        var sum = SIMD4<Double>.zero, total = 0.0
        func donor(_ c: UInt32, _ distance: Int) {
          let w = 1 / Double(distance)
          sum +=
            SIMD4(
              Double(c & 255), Double(c >> 8 & 255), Double(c >> 16 & 255),
              Double(c >> 24)) * w
          total += w
        }
        if l > 0 { donor(sample(l - 1, y), x - l + 1) }
        if r < width { donor(sample(r, y), r - x) }
        if t > 0 { donor(sample(x, t - 1), y - t + 1) }
        if b < height { donor(sample(x, b), b - y) }
        let rgba = sum / total
        var value: UInt32 = 0
        for i in 0..<4 { value |= UInt32(rgba[i].rounded()) << (8 * i) }
        output.append(value)
      }
    }
    return bitmap(output, box)
  }

  /// Merge nearby strokes on consecutive scanlines into schematic bands.
  package func simplified(_ selection: CGRect) -> CGImage? {
    let box = selection.integral.intersection(bounds)
    guard !box.isEmpty else { return nil }
    let w = Int(box.width), h = Int(box.height)
    let x0 = Int(box.minX), y0 = Int(box.minY)
    let bg = sample(x0, y0)
    var output = [UInt32](repeating: bg, count: w * h)
    var rows = [Bool](repeating: false, count: h + 1)
    var start = 0
    for y in 0...h {
      rows[y] = y < h && (0..<w).contains { differs(sample(x0 + $0, y0 + y), bg) }
      if rows[y] { continue }
      defer { start = y + 1 }
      guard y > start else { continue }
      var left = -1, last = -1
      func closeBand() {
        guard left >= 0 else { return }
        let fill: UInt32 = y - start > 32 ? 0xFFE8C599 : 0xFFA58664
        for j in start..<y {
          for i in left...last { output[j * w + i] = fill }
        }
        left = -1
      }
      for x in 0..<w {
        if x - last > 10 { closeBand() }
        if (start..<y).contains(where: { differs(sample(x0 + x, y0 + $0), bg) }) {
          if left < 0 { left = x }
          last = x
        }
      }
      closeBand()
    }
    return bitmap(output, box)
  }

  package func inspect(_ point: CGPoint, selection: CGRect, scale: CGFloat) -> String {
    let x = Int(point.x), y = Int(point.y)
    let box = selection.integral.intersection(bounds)
    guard !box.isEmpty, scale > 0 else { return "" }
    let color = sample(x, y)
    func rgb(_ pixel: UInt32) -> [Double] {
      [0, 8, 16].map { Double(pixel >> $0 & 255) / max(1, Double(pixel >> 24)) }
    }
    func luminance(_ pixel: UInt32) -> Double {
      zip(rgb(pixel), [0.2126, 0.7152, 0.0722]).reduce(0) { value, component in
        let (v, weight) = component
        return value + weight * (v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4))
      }
    }
    let components = rgb(color)
    let r = components[0], g = components[1], b = components[2]
    let high = max(r, g, b), low = min(r, g, b), delta = high - low
    let light = (high + low) / 2
    let saturation = delta == 0 ? 0 : delta / (1 - abs(2 * light - 1))
    let hue =
      delta == 0 ? 0 : high == r ? (g - b) / delta : high == g ? 2 + (b - r) / delta : 4 + (r - g) / delta
    let values = components.map { Int(($0 * 255).rounded()) }
    let hex = String(format: "#%02X%02X%02X", values[0], values[1], values[2])
    let hsl = String(
      format: "%.0f° %.0f%% %.0f%%", (hue * 60 + 360).truncatingRemainder(dividingBy: 360), saturation * 100,
      light * 100)
    let a = luminance(color), c = luminance(sample(Int(box.minX), Int(box.minY)))
    let contrast = String(format: "%.2f", (max(a, c) + 0.05) / (min(a, c) + 0.05))
    let size = String(format: "%.1f × %.1f pt", box.width / scale, box.height / scale)
    return """
      \(Int(box.width)) × \(Int(box.height)) px   ·   \(size)
      x \(Int(box.minX))   y \(Int(box.minY))   ↔ \(width-Int(box.maxX))   ↕ \(height-Int(box.maxY)) px
      \(hex)   rgb(\(values[0]), \(values[1]), \(values[2]))
      hsl(\(hsl))   ·   \(contrast):1
      """
  }
}

extension PixelTools {
  /// Approximate one axis-aligned control inside a flat margin. These are visual
  /// measurements, not the source application's constraints or font metrics.
  package func css(in selection: CGRect, scale: CGFloat) -> String {
    let area = selection.integral.intersection(bounds)
    guard !area.isEmpty, scale > 0 else { return "" }
    let box = foreground(in: area)
    let left = Int(box.minX), right = Int(box.maxX) - 1
    let top = Int(box.minY), bottom = Int(box.maxY) - 1
    let midX = Int(box.midX), midY = Int(box.midY)
    let background = sample(Int(area.minX), Int(area.minY))
    let edge = sample(midX, top)
    let limit = min(24, Int(min(box.width, box.height)) / 4)
    var border = 0
    for i in 1...max(1, limit) where i <= limit {
      if differs(sample(midX, top + i), edge) && differs(sample(left + i, midY), sample(left, midY)) {
        border = i
        break
      }
    }
    var radius = 0
    while radius < Int(min(box.width, box.height)) / 2 && !differs(sample(left + radius, top), background) {
      radius += 1
    }
    let inset = min(border + 1, limit)
    let fill = sample(midX, top + inset)
    let end = sample(midX, bottom - inset)
    func px(_ value: Int) -> String {
      String(format: "%.1fpx", locale: Locale(identifier: "en_US_POSIX"), Double(value) / scale)
    }
    func hex(_ value: UInt32) -> String {
      let alpha = value >> 24
      let rgb = [0, 8, 16].map { (value >> $0 & 255) * 255 / max(1, alpha) }
      return String(format: "#%02X%02X%02X%02X", rgb[0], rgb[1], rgb[2], alpha)
    }
    func spacing(_ values: [Int]) -> String { values.map(px).joined(separator: " ") }
    let margins = [
      top - Int(area.minY), Int(area.maxX) - right - 1, bottom.distance(to: Int(area.maxY) - 1),
      left - Int(area.minX),
    ]
    var lines = [
      "width: \(px(Int(box.width)));", "height: \(px(Int(box.height)));",
      "margin: \(spacing(margins));", "border-radius: \(px(radius));",
    ]
    if border > 0 { lines.append("border: \(px(border)) solid \(hex(edge));") }
    lines.append(
      differs(fill, end)
        ? "background: linear-gradient(\(hex(fill)), \(hex(end)));" : "background: \(hex(fill));")
    // Ignore the rounded corners when inferring the text inset.
    let inner = box.insetBy(dx: CGFloat(max(inset, radius)), dy: CGFloat(inset))
    if inner.width > 1 && inner.height > 1 {
      let content = foreground(in: inner)
      if content != inner {
        let padding = [
          Int(content.minY) - top, right + 1 - Int(content.maxX),
          bottom + 1 - Int(content.maxY), Int(content.minX) - left,
        ].map { max(0, $0 - border) }
        lines.append("padding: \(spacing(padding));")
        if abs(padding[1] - padding[3]) <= 2 { lines.append("text-align: center;") }
      }
    }
    let below = sample(midX, bottom + 1)
    if bottom + 1 < Int(area.maxY), below != background && !differs(below, background) {
      var depth = 1
      while bottom + depth + 1 < Int(area.maxY), sample(midX, bottom + depth + 1) != background { depth += 1 }
      lines.append("box-shadow: 0 \(px(depth/2)) \(px(depth)) \(hex(below));")
    }
    return lines.joined(separator: "\n")
  }
}
