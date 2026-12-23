import SwiftUI
import UniformTypeIdentifiers

extension AppController {
  func openFiles() {
    NSApp.activate(ignoringOtherApps: true)
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [
      .image, .movie, UTType(filenameExtension: "recorteimage")!, UTType(filenameExtension: "recortevideo")!,
    ]
    panel.allowsMultipleSelection = true
    if panel.runModal() == .OK, let url = panel.url {
      if url.pathExtension.lowercased() == "recorteimage" { openImageProject(url); return }
      if url.pathExtension.lowercased() == "recortevideo" {
        editVideo(url)
        return
      }
      if (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType?.conforms(to: .movie))
        == true
      {
        editVideo(url)
        return
      }
      if panel.urls.count > 1 {
        let items = panel.urls.compactMap {
          NSImage(contentsOf: $0)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        if let joined = compose(items, vertical: true) { show(joined) }
        return
      }
      if let image = NSImage(contentsOf: url), image.isValid {
        show(image)
      } else {
        let error = NSAlert()
        error.messageText = L("Could not open the image.")
        error.runModal()
      }
    }
  }

  func pinFile() {
    let open = NSOpenPanel()
    open.allowedContentTypes = [.image]
    if open.runModal() == .OK, let url = open.url, let img = NSImage(contentsOf: url) {
      preview(img, pinned: true)
    }
  }

  func openVideo() {
    let p = NSOpenPanel()
    p.title = L("Video Editor")
    p.allowedContentTypes = [
      .quickTimeMovie, .mpeg4Movie, UTType(filenameExtension: "m4v")!,
      UTType(filenameExtension: "recortevideo")!,
    ]
    if p.runModal() == .OK, let url = p.url { editVideo(url) }
  }

  func sampleColor() {
    sampler.show { color in
      guard let c = color?.usingColorSpace(.sRGB) else { return }
      let hex = String(
        format: "#%02X%02X%02X", Int(round(c.redComponent * 255)),
        Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(hex, forType: .string)
      Task { @MainActor in info(L("Color copied"), hex) }
    }
  }
}
