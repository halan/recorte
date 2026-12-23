import AppKit
import Capture
import ImageEditing
import MacAdapters

struct MaskControls: Equatable {
  var count = 0
  var matches = 0
  var loading = false
  var snapping = true
  var effect: AnnotationTool?
  var sensitive = false
}

@MainActor
final class MaskTool {
  enum Gesture {
    case draw(CGPoint, MaskTargets.Hit?, additive: Bool)
    case move(CGPoint)
    case resize(Int, SelectionGrip, CGRect, CGPoint)
  }

  private(set) var map: EdgeMap?
  private(set) var text: MaskTargets?
  private(set) var loading = false
  var selection: Set<Int> = []
  var matches: [CGRect] = []
  var sensitive = false
  var snap = true
  var target: MaskTargets.Hit?
  var manual: CGRect?
  var proposal: SelectionPreview?
  var gesture: Gesture?
  var lastPoint: CGPoint?
  var checkpointed = false
  var tracking: NSTrackingArea?
  var changed: ((MaskControls) -> Void)?

  func prepare(_ image: NSImage, status: @escaping @MainActor @Sendable () -> Void) {
    guard !loading, text == nil,
      let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    else { return }
    loading = true
    let size = image.size
    status()
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let edges = EdgeMap(source, width: size.width)
      DispatchQueue.main.async { [weak self] in
        self?.map = edges
        status()
      }
      let index = try? VisionMaskTargets().detect(in: source, displayedAt: size)
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.text = index
        self.loading = false
        status()
      }
    }
  }

  func hit(at point: CGPoint) -> MaskTargets.Hit? {
    if let hit = text?.hit(at: point) { return hit }
    if let rect = map?.object(at: point) { return MaskTargets.Hit(box: rect) }
    return nil
  }

  func resetPreview() {
    gesture = nil
    checkpointed = false
    target = nil
    manual = nil
    proposal = nil
  }

  func clear() {
    resetPreview()
    selection = []
    matches = []
    sensitive = false
    lastPoint = nil
  }
}
