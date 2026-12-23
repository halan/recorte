import SwiftUI
import UniformTypeIdentifiers

enum EditorAction: CaseIterable {
  case diff, report, link, text, preview, rotate, flip, resize, jpeg, tiff, pdf

  var title: String {
    switch self {
    case .diff: return L("Visual Diff…")
    case .report: return L("Bug report…")
    case .link: return L("Expiring link…")
    case .text: return L("Capture Text")
    case .preview: return L("Floating preview")
    case .rotate: return L("Rotate 90°")
    case .flip: return L("Flip")
    case .resize: return L("Resize…")
    case .jpeg: return L("Export JPEG…")
    case .tiff: return L("Export TIFF…")
    case .pdf: return L("Export PDF…")
    }
  }
}

extension Editor {
  func modified(_ image: NSImage) { router?.show(image) }
  func performMore(_ action: EditorAction) {
    guard !holdForMatches(resume: { $0.performMore(action) }) else { return }
    guard let data = canvas.png(), let rep = NSBitmapImageRep(data: data),
      let cg = rep.cgImage, let image = NSImage(captureData: data, scale: canvas.imageScale)
    else { return }
    switch action {
    case .diff: comparePixels(cg)
    case .report: bugReport(data)
    case .link: shareTemporarily(data)
    case .text: router?.recognize(image)
    case .preview: router?.preview(image, pinned: false)
    case .rotate, .flip:
      let rotate = action == .rotate
      let w = rotate ? cg.height : cg.width
      let h = rotate ? cg.width : cg.height
      guard
        let ctx = CGContext(
          data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return }
      if rotate {
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.rotate(by: -.pi / 2)
      } else {
        ctx.translateBy(x: CGFloat(w), y: 0)
        ctx.scaleBy(x: -1, y: 1)
      }
      ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
      if let out = ctx.makeImage() {
        modified(NSImage(cgImage: out, size: out.pointSize(at: canvas.imageScale)))
      }
    case .resize:
      let a = NSAlert()
      a.messageText = L("Width in pixels")
      a.informativeText = L("Height will scale proportionally.")
      let field = NSTextField(string: String(cg.width))
      field.frame = NSRect(x: 0, y: 0, width: 180, height: 24)
      a.accessoryView = field
      a.addButton(withTitle: L("Resize"))
      a.addButton(withTitle: L("Cancel"))
      guard a.runModal() == .alertFirstButtonReturn else { return }
      let w = field.integerValue
      guard w > 0, w <= 16000 else {
        info(L("Choose a width between 1 and 16000 pixels."))
        return
      }
      let h = max(1, w * cg.height / cg.width)
      guard w * h <= 65_000_000,
        let ctx = CGContext(
          data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else {
        info(L("Image too large."))
        return
      }
      ctx.interpolationQuality = .high
      ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
      if let output = ctx.makeImage() {
        modified(NSImage(cgImage: output, size: output.pointSize(at: canvas.imageScale)))
      }
    case .jpeg, .tiff, .pdf:
      let type: UTType = action == .jpeg ? .jpeg : action == .tiff ? .tiff : .pdf
      let panel = NSSavePanel()
      panel.allowedContentTypes = [type]
      panel.nameFieldStringValue = baseName() + "." + (type.preferredFilenameExtension ?? "jpg")
      panel.beginSheetModal(for: self) { result in
        guard result == .OK, let url = panel.url else { return }
        do {
          var bytes: Data?
          if action == .pdf {
            let view = NSImageView(frame: NSRect(origin: .zero, size: image.size))
            view.image = image
            bytes = view.dataWithPDF(inside: view.bounds)
          } else {
            bytes = rep.representation(
              using: action == .jpeg ? .jpeg : .tiff,
              properties: [.compressionFactor: UserDefaults.standard.double(forKey: "quality")])
          }
          guard let bytes else { throw CocoaError(.fileWriteUnknown) }
          try bytes.write(to: url, options: .atomic)
          self.title = url.lastPathComponent
        } catch { NSApp.presentError(error) }
      }
    }
  }
}
