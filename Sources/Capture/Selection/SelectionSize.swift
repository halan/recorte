import CoreGraphics

/// A size in display points. The driven edge changes when editing height instead of width.
package enum SelectionSize {
  package enum Axis { case width, height }

  package static func fitting(
    _ proposed: CGSize, in limit: CGSize, ratio: CGFloat? = nil,
    drivenBy axis: Axis = .width
  ) -> CGSize? {
    guard proposed.width >= 3, proposed.height >= 3, proposed.width <= limit.width,
      proposed.height <= limit.height, proposed.width.isFinite, proposed.height.isFinite
    else { return nil }
    guard let ratio else { return proposed }
    guard ratio.isFinite, ratio > 0 else { return nil }
    let target = axis == .height ? proposed.height : proposed.width / ratio
    let fitted = min(target, limit.height.rounded(.down), limit.width.rounded(.down) / ratio)
    let size = CGSize(width: (fitted * ratio).rounded(), height: fitted.rounded())
    return size.width >= 3 && size.height >= 3 ? size : nil
  }
}
