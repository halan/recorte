/// Explicit destinations take priority over the general preview preference.
package enum CaptureAction: Sendable {
  case standard, annotate, copy, save, pin
}

package struct CaptureDelivery: Equatable {
  package enum Destination { case editor, preview, pin, save, clipboard, text }
  package let destination: Destination
  package let saveAutomatically: Bool
  package let copyToClipboard: Bool

  package init(action: CaptureAction, ocr: Bool, preview: Bool, autoSave: Bool, autoCopy: Bool) {
    saveAutomatically = !ocr && action == .standard && autoSave
    copyToClipboard = !ocr && (action == .copy || autoCopy)
    if ocr {
      destination = .text
      return
    }
    switch action {
    case .standard: destination = preview ? .preview : .editor
    case .annotate: destination = .editor
    case .copy: destination = .clipboard
    case .save: destination = .save
    case .pin: destination = .pin
    }
  }
}
