import AppKit
import Capture
import MacAdapters

extension AppController {
  func receive(
    _ data: Data, ocr: Bool = false, action: CaptureAction = .standard, scale: CGFloat = 1,
    sourceRect: CGRect? = nil, scroll: ScrollMetadata? = nil, firstImage: Bool = true
  ) {
    guard let image = NSImage(captureData: data, scale: scale) else { return }
    let defaults = UserDefaults.standard
    let delivery = CaptureDelivery(
      action: action, ocr: ocr, preview: defaults.bool(forKey: "preview"),
      autoSave: defaults.bool(forKey: "autoSave"), autoCopy: defaults.bool(forKey: "autoCopy"))
    if delivery.destination == .text {
      recognize(image)
      return
    }
    let origin = sourceRect ?? PreviewTransition.fallback(for: image)
    shutter.play(in: origin, firstImage: firstImage)
    library.add(data, scale: scale, image: image, region: sourceRect)
    var overlay: OverlayPanel?
    if delivery.copyToClipboard {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setData(data, forType: .png)
    }
    switch delivery.destination {
    case .editor:
      if defaults.bool(forKey: "preview") {
        makePreview(image, scale: scale, sourceRect: origin, scroll: scroll)
      }
      presentWindow(Editor(image, router: self, scroll: scroll))
    case .save:
      if let panel = makePreview(image, scale: scale, sourceRect: origin) {
        Task {
          await panel.waitForArrival()
          if previews.contains(panel) { saveOverlays([panel]) }
        }
      }
    case .pin: makePreview(image, pinned: true, scale: scale, sourceRect: origin)
    case .preview:
      overlay = makePreview(image, scale: scale, sourceRect: origin, scroll: scroll)
      if defaults.bool(forKey: "alsoEdit") { presentWindow(Editor(image, router: self, scroll: scroll)) }
    case .clipboard:
      if defaults.bool(forKey: "preview") {
        makePreview(image, scale: scale, sourceRect: origin, scroll: scroll)
      }
    case .text: break
    }
    if delivery.saveAutomatically, let path = defaults.string(forKey: "exportFolder"),
      !path.isEmpty,
      let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    {
      let format = ScreenshotExport()
      let name = baseName()
      overlay?.automaticSavePending = true
      DispatchQueue.global(qos: .utility).async { [weak overlay] in
        let result = Result {
          try format.save(cg, scale: scale, folder: URL(fileURLWithPath: path), name: name)
        }
        DispatchQueue.main.async { [weak overlay] in
          overlay?.automaticSavePending = false
          switch result {
          case .success: overlay?.savedAutomatically = true
          case .failure(let error):
            overlay?.saveFailed = true
            NSApp.presentError(error)
          }
        }
      }
    }
  }
}
