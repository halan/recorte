import AppKit
import ImageEditing
import MacAdapters

/// Prepare highlighter word geometry on demand, once per image.
@MainActor
final class MarkerTool {
  private let detector: any TextLayoutDetecting
  private var layout: TextLayout?
  private var bitmap: CGImage?
  private var imageSize: CGSize = .zero
  private var loading = false
  var mode = MarkerMode.text

  init(detector: any TextLayoutDetecting = VisionTextLayout()) {
    self.detector = detector
  }

  func prepare(_ image: NSImage, status: @escaping @MainActor @Sendable (Bool) -> Void) {
    if bitmap == nil {
      bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
      imageSize = image.size
    }
    guard let bitmap, mode == .text, layout == nil, !loading else { return }
    loading = true
    status(true)
    DispatchQueue.global(qos: .userInitiated).async { [detector, imageSize, weak self] in
      let lines = try? detector.layout(of: bitmap, displayedAt: imageSize)
      DispatchQueue.main.async {
        guard let self else { return }
        self.layout = lines
        self.loading = false
        status(false)
      }
    }
  }

  func begin(_ mark: inout Mark, modifiers: NSEvent.ModifierFlags) {
    let rects = layout?.selection(from: mark.a, to: mark.a) ?? []
    mark.markerMode = mode.resolved(
      hasText: !rects.isEmpty, shift: modifiers.contains(.shift),
      option: modifiers.contains(.option))
    if mark.markerMode == .text { mark.textRegions = rects }
    if let bitmap {
      mark.onDarkPaper = MarkerRenderer.isDark(bitmap, at: mark.a, size: imageSize)
    }
  }

  func extend(_ mark: inout Mark, to point: CGPoint) {
    switch mark.markerMode {
    case .text:
      mark.textRegions = layout?.selection(from: mark.a, to: point) ?? []
      mark.b = point
    case .straight:
      mark.b = CGPoint(x: point.x, y: mark.a.y)
    case .freehand:
      if mark.b != point { mark.points.append(mark.b) }
      mark.b = point
    }
  }
}
