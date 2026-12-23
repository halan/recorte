import AppKit

/// Window geometry is in screen points. The bitmap retains every captured pixel.
enum EditorSizing {
  static func limit(on visibleFrame: CGRect) -> CGSize {
    CGSize(width: floor(visibleFrame.width * 2 / 3), height: floor(visibleFrame.height * 2 / 3))
  }

  static func openingFrame(on display: CGRect, paper: CGSize, chrome: CGSize) -> CGRect {
    let limit = limit(on: display)
    let width = min(limit.width, max(960, ceil(paper.width + chrome.width + 56)))
    let height = min(limit.height, max(620, ceil(paper.height + chrome.height + 36)))
    return CGRect(
      x: floor(display.midX - width / 2), y: floor(display.midY - height / 2),
      width: width, height: height)
  }

  static func zoom(paper: CGSize, viewport: CGSize) -> CGFloat {
    guard paper.width > 0, paper.height > 0 else { return 1 }
    if paper.width <= viewport.width && paper.height <= viewport.height { return 1 }
    return min(
      1, max(1, viewport.width - 56) / paper.width,
      max(1, viewport.height - 36) / paper.height)
  }
}
