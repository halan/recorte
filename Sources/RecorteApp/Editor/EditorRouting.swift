import AppKit

@MainActor
protocol EditorRouting: AnyObject {
  func takeScreenshot(for editor: Editor)
  func show(_ image: NSImage)
  func preview(_ image: NSImage, pinned: Bool)
  func recognize(_ image: NSImage)
  var library: HistoryModel { get }
  var privacyRules: PrivacyRuleBook { get }
  func automaticPrivacyScan(for image: NSImage) -> PrivacyScan?
  func openAIShare(_ image: CGImage, scale: CGFloat)
}

extension AppController: EditorRouting {
  func takeScreenshot(for editor: Editor) {
    guard !busy, recorder == nil, picker == nil, scroll == nil, ensureScreenAccess() else { return }
    editor.canvas.finishText()
    editor.orderOut(nil)
    let selection = makeAreaPicker(includingPreviews: true)
    picker = selection
    selection.start(scrolling: false) { [weak self, weak editor, weak selection] box, _ in
      guard let self, let editor, self.picker === selection else { return }
      self.picker = nil
      guard let box else { self.windows.present(editor); return }
      self.captureLive(
        .region(box),
        insertion: { [weak self, weak editor] image in
          guard let self, let editor, self.windows.openWindows.contains(editor) else { return }
          self.windows.present(editor)
          if let image { editor.placeScreenshot(image) }
        })
    }
  }

  func automaticPrivacyScan(for image: NSImage) -> PrivacyScan? {
    guard UserDefaults.standard.bool(forKey: "scanPreview") else { return nil }
    // A covered preview has different pixels. Never pass its original scan to the editor.
    if let panel = previews.first(where: { $0.shot === image && $0.sourceImage === image }),
      let scan = panel.privacyScan, scan.coveredPreview == nil
    {
      return scan
    }
    guard let pixels = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    return PrivacyScan(pixels, book: privacyRules)
  }

  func review(_ image: CGImage, scale: CGFloat) {
    openPrivacyReview(PrivacyScan(image, book: privacyRules), scale: scale)
  }

  func openPrivacyReview(_ scan: PrivacyScan, scale: CGFloat = 1) {
    let image = NSImage(cgImage: scan.source, size: scan.source.pointSize(at: scale))
    presentWindow(Editor(image, router: self, review: scan))
  }

  func openAIShare(_ image: CGImage, scale: CGFloat) {
    presentWindow(
      host(
        AIShare(image: image, scale: scale, mcp: UserDefaults.standard.bool(forKey: "preferMCP")),
        L("Send to AI")
      ))
  }
}
