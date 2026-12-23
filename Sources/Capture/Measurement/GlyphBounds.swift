import CoreGraphics

extension EdgeMap {
  /// Project a small connected stroke onto the measurement axis. The nearest
  /// pixel on the cursor line can be inset from the tangent of a round letter
  /// or from the top of a diagonal. Keep the raw hit for ambiguous silhouettes.
  func glyphBoundary(
    hit: Int, origin: Int, cross: Int, horizontal: Bool, direction: Int
  ) -> Int? {
    let limit = horizontal ? width : height
    let across = horizontal ? height : width
    guard hit > 0, hit < limit, origin >= 0, origin < limit, cross >= 0, cross < across,
      (hit - origin) * direction > 0
    else { return nil }
    let seed = direction > 0 ? hit : hit - 1
    let reference = direction > 0 ? hit - 1 : hit
    let maxSize = min(128, max(1, Int(32 * scale)))
    let stride = 2 * maxSize + 1

    func ink(_ i: Int, _ j: Int) -> Bool {
      differsFromBackdrop(i, j, reference: reference, cross: cross, horizontal: horizontal)
    }
    // Skip broad flat surfaces before allocating the local search buffer.
    guard ink(seed, cross), !ink(origin, cross) else { return nil }
    let reach = min(maxSize, direction > 0 ? limit - 1 - seed : seed)
    guard (0...reach).contains(where: { !ink(seed + direction * $0, cross) }) else { return nil }

    // Long rules and full-width stripes also end within a few pixels along
    // the ray. Reject them before following their connected surface.
    let step = cross >= maxSize ? -1 : 1
    if (0..<across).contains(cross + step * maxSize),
      (1...maxSize).allSatisfy({ ink(seed, cross + $0 * step) })
    {
      return nil
    }

    var low = seed
    var high = seed
    var bottom = cross
    var top = cross
    var seen = [Bool](repeating: false, count: stride * stride)
    var pending = [(seed, cross)]
    var count = 0
    seen[maxSize * stride + maxSize] = true
    while let (i, j) = pending.popLast() {
      count += 1
      low = min(low, i)
      high = max(high, i)
      bottom = min(bottom, j)
      top = max(top, j)
      guard high - low < maxSize, top - bottom < maxSize,
        direction > 0 ? low > origin : high < origin
      else { return nil }
      // Eight neighbors preserve diagonal strokes at 1x. Never bridge a
      // background pixel to a neighboring letter, a separator or another row.
      for y in max(0, j - 1)...min(across - 1, j + 1) {
        for x in max(0, i - 1)...min(limit - 1, i + 1) {
          let key = (y - cross + maxSize) * stride + (x - seed + maxSize)
          if seen[key] { continue }
          seen[key] = true
          if ink(x, y) { pending.append((x, y)) }
        }
      }
    }
    let w = horizontal ? high - low + 1 : top - bottom + 1
    let h = horizontal ? top - bottom + 1 : high - low + 1
    guard w >= Int(2 * scale), h >= Int(4 * scale), w <= 2 * h,
      count * 10 < w * h * 9
    else { return nil }
    return direction > 0 ? low : high + 1
  }
}
