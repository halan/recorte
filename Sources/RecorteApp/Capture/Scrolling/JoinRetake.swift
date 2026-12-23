import AppKit
import Capture

extension ScrollSession {
  func beginRetake(_ index: Int, in model: ScrollReviewModel) {
    guard !closed, retaking == nil, let window = reviewWindow,
      model.document.joins.indices.contains(index)
    else { return }
    pendingReview = model
    retaking = index
    let row = model.document.joins[index].row
    let radius = max(48, Int(rect.height * scale / 2))
    let band = max(0, row - radius)..<min(model.document.height, row + radius)
    thumb = model.document.render(rows: band).map { NSImage(cgImage: $0, size: .zero) }
    message = L("Center join %ld, then recapture.", index + 1)
    window.orderOut(nil)
    border?.orderFrontRegardless()
    panel?.orderFrontRegardless()
  }

  /// This is a single user-initiated frame. The rolling capture timer stays off.
  func replaceJoin() {
    guard !closed, let index = retaking, let model = pendingReview, !replacing,
      ensureScreenAccess()
    else { return }
    replacing = true
    message = L("Matching both sides…")
    let current = model.document
    sample { [weak self] frame in
      DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        var next = current
        let success = frame.map { next.retake(join: index, using: $0) } ?? false
        DispatchQueue.main.async { [weak self, next] in
          guard let self, !self.closed, self.retaking == index, let model = self.pendingReview
          else { return }
          self.replacing = false
          guard success else {
            self.message = L("Show more text above and below the join.")
            return
          }
          model.applyRetake(next, at: index)
          self.endRetake()
        }
      }
    }
  }

  func endRetake() {
    guard !closed, !replacing, retaking != nil else { return }
    retaking = nil
    pendingReview = nil
    border?.orderOut(nil)
    panel?.orderOut(nil)
    thumb = last.map { NSImage(cgImage: $0, size: .zero) }
    NSApp.activate(ignoringOtherApps: true)
    reviewWindow?.makeKeyAndOrderFront(nil)
  }
}
