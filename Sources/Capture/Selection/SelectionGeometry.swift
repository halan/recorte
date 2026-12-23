import CoreGraphics

package func placeSelection(_ r: CGRect, in bounds: CGRect, scale: CGFloat = 1) -> CGRect {
  guard r.width <= bounds.width, r.height <= bounds.height else { return .zero }
  return CGRect(
    x: min(max((r.minX * scale).rounded() / scale, bounds.minX), bounds.maxX - r.width),
    y: min(max((r.minY * scale).rounded() / scale, bounds.minY), bounds.maxY - r.height),
    width: r.width, height: r.height)
}

// Fit a ratio around the stationary edge or corner, in display points.
package func proportionalBox(
  _ proposed: CGRect, ratio: CGFloat, anchor: CGPoint,
  xDirection: CGFloat, yDirection: CGFloat, bounds: CGRect
) -> CGRect {
  func room(_ p: CGFloat, _ direction: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
    if direction == 0 { return 2 * min(p - low, high - p) }
    return direction > 0 ? high - p : p - low
  }
  let maxWidth = room(anchor.x, xDirection, bounds.minX, bounds.maxX)
  let maxHeight = room(anchor.y, yDirection, bounds.minY, bounds.maxY)
  let wanted = max(
    yDirection == 0 ? 0 : proposed.height,
    xDirection == 0 ? 0 : proposed.width / ratio)
  let height = min(maxHeight, maxWidth / ratio, max(wanted, 3, 3 / ratio))
  let w = (height * ratio).rounded()
  let h = height.rounded()
  return placeSelection(
    CGRect(
      x: anchor.x - (1 - xDirection) * w / 2,
      y: anchor.y - (1 - yDirection) * h / 2, width: w, height: h), in: bounds)
}

package func captureBarFrame(for box: CGRect, size: CGSize, in bounds: CGRect, gap: CGFloat = 37)
  -> CGRect
{
  let below = box.minY - gap - size.height
  let above = box.maxY + gap
  let y =
    below >= bounds.minY + 6
    ? below : (above + size.height <= bounds.maxY - 6 ? above : bounds.minY + 18)
  return placeSelection(
    CGRect(
      x: box.midX - size.width / 2, y: y,
      width: size.width, height: size.height), in: bounds)
}

package func frozenSelection(_ image: CGImage, box: CGRect, display: CGSize) -> CGImage? {
  guard display.width > 0, display.height > 0, !box.isEmpty,
    CGRect(origin: .zero, size: display).contains(box)
  else { return nil }
  let x = CGFloat(image.width) / display.width
  let y = CGFloat(image.height) / display.height
  return image.cropping(
    to: CGRect(
      x: box.minX * x, y: (display.height - box.maxY) * y,
      width: box.width * x, height: box.height * y))
}
