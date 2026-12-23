import SwiftUI
import UniformTypeIdentifiers

extension AppController {
  func combine() {
    let p = NSOpenPanel()
    p.allowsMultipleSelection = true
    p.allowedContentTypes = [.image]
    p.message = L("Select images in filename order.")
    guard p.runModal() == .OK else { return }
    let images = p.urls.sorted {
      $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
    }.compactMap {
      NSImage(contentsOf: $0)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
    guard images.count > 1 else {
      info(L("Select at least two images."))
      return
    }
    let alert = NSAlert()
    alert.messageText = L("Combine images")
    alert.informativeText = L("Overlap in pixels to remove repeated strips")
    let overlap = NSTextField(string: "0")
    overlap.frame = NSRect(x: 0, y: 0, width: 220, height: 24)
    alert.accessoryView = overlap
    for name in [L("Vertical"), L("Horizontal"), L("Cancel")] { alert.addButton(withTitle: name) }
    let result = alert.runModal()
    guard result != .alertThirdButtonReturn else { return }
    guard
      let joined = compose(
        images, vertical: result == .alertFirstButtonReturn, overlap: overlap.integerValue)
    else {
      info(L("Check the overlap and image dimensions."))
      return
    }
    show(joined)
  }
}
