import MacAdapters
import SwiftUI

/// One item for both image editors and file-only drop targets. Only the rendered
/// PNG goes into the private staging directory, never the editor's source file.
struct DraggedPNG {
  static let root = FileManager.default.temporaryDirectory
    .appendingPathComponent("RecorteDrags", isDirectory: true)
  static let lifetime: TimeInterval = 600
  let url: URL

  init(_ png: Data, name: String, directory: URL = Self.root) throws {
    let folder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    do {
      url = try saveUniquePNG(png, folder: folder, name: name)
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }

  func remove() {
    try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
  }

  static func expire(_ folder: URL, after delay: TimeInterval = lifetime) {
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
      try? FileManager.default.removeItem(at: folder)
    }
  }

  /// Recover stale transfers after an early exit. Ignore unrelated files.
  static func clean(directory: URL = root, now: Date = Date()) {
    let files = FileManager.default
    let keys: Set<URLResourceKey> = [
      .isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey,
    ]
    for folder
      in (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)))
      ?? []
    {
      guard UUID(uuidString: folder.lastPathComponent) != nil,
        let info = try? folder.resourceValues(forKeys: keys), info.isDirectory == true,
        info.isSymbolicLink == false, let date = info.contentModificationDate
      else { continue }
      let delay = lifetime - max(0, now.timeIntervalSince(date))
      if delay <= 0 {
        try? files.removeItem(at: folder)
      } else {
        expire(folder, after: delay)
      }
    }
  }
}

/// Begin the AppKit session immediately. Large PNG encodes and file writes
/// should never delay the first pointer event or run for an unused format.
final class DragProvider: NSObject, NSPasteboardItemDataProvider {
  let image: CGImage
  let name: String
  let directory: URL
  let scale: CGFloat
  private lazy var data = image.pngData(scale: scale)
  private(set) var file: DraggedPNG?

  init(image: CGImage, name: String, scale: CGFloat = 1, directory: URL = DraggedPNG.root) {
    self.image = image
    self.name = name
    self.scale = scale
    self.directory = directory
  }

  func item() -> NSPasteboardItem {
    let item = NSPasteboardItem()
    item.setDataProvider(self, forTypes: [.fileURL, .png])
    return item
  }

  func pasteboard(
    _ pasteboard: NSPasteboard?, item: NSPasteboardItem,
    provideDataForType type: NSPasteboard.PasteboardType
  ) {
    guard let data else { return }
    if type == .png {
      item.setData(data, forType: .png)
    } else if type == .fileURL {
      if file == nil {
        file = try? DraggedPNG(data, name: name, directory: directory)
        if let file { DraggedPNG.expire(file.url.deletingLastPathComponent()) }
      }
      if let file { item.setString(file.url.absoluteString, forType: .fileURL) }
    }
  }
}

struct ScreenshotDrag: NSViewRepresentable {
  let render: () -> CGImage?
  var scale: CGFloat = 1
  var edit: (() -> Void)?
  var dropped: ((Bool) -> Void)?

  final class Handle: NSView, NSDraggingSource {
    var source: ScreenshotDrag?
    private var press: CGPoint?
    private func displacement(_ event: NSEvent) -> CGPoint {
      guard let press, let window else { return .zero }
      let point = window.convertPoint(toScreen: event.locationInWindow)
      return CGPoint(x: point.x - press.x, y: point.y - press.y)
    }
    private var transfer: DragProvider?
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
      addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
      press = window?.convertPoint(toScreen: event.locationInWindow)
      (window as? OverlayPanel)?.beginSwipe()
    }

    override func mouseUp(with event: NSEvent) {
      defer { press = nil }
      if let panel = window as? OverlayPanel, press != nil {
        let moved = panel.swipeDirection != .pending
        panel.finishSwipe(displacement(event))
        if moved { return }
      }
      if press != nil, event.clickCount == 2 { source?.edit?() }
    }

    override func mouseDragged(with event: NSEvent) {
      guard press != nil, transfer == nil else { return }
      let delta = displacement(event)
      let overlay = window as? OverlayPanel
      if let overlay {
        guard overlay.updateSwipe(delta, allowExport: true) else { return }
      } else if hypot(delta.x, delta.y) < 3 {
        return
      }
      self.press = nil
      guard let pixels = source?.render() else { return }
      let image = NSImage(cgImage: pixels, size: .zero)
      let payload = DragProvider(
        image: pixels, name: baseName(), scale: overlay?.captureScale ?? source?.scale ?? 1)
      let writer: NSPasteboardWriting
      if let movie = overlay?.recordingURL { writer = movie as NSURL } else { writer = payload.item() }
      let item = NSDraggingItem(pasteboardWriter: writer)
      let point = convert(event.locationInWindow, from: nil)
      let scale = min(1, 160 / image.size.width, 116 / image.size.height)
      let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
      let cursorFrame = CGRect(
        x: point.x - size.width / 2, y: point.y - size.height / 2,
        width: size.width, height: size.height)
      let frame =
        overlay == nil ? cursorFrame : PreviewGesture.dragFrame(image: image.size, in: bounds)
      item.setDraggingFrame(frame, contents: image)
      transfer = payload
      overlay?.exporting = true
      overlay?.alphaValue = 0.4
      let session = beginDraggingSession(with: [item], event: event, source: self)
      if overlay != nil { session.draggingFormation = .none }
      session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(
      _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    )
      -> NSDragOperation
    { .copy }

    func draggingSession(
      _ session: NSDraggingSession, endedAt point: NSPoint,
      operation: NSDragOperation
    ) {
      if let panel = window as? OverlayPanel {
        panel.exporting = false
        if !panel.pinned { panel.alphaValue = 1 }
      }
      guard let payload = transfer else { return }
      transfer = nil
      guard !operation.isEmpty else {
        payload.file?.remove()
        return
      }
      source?.dropped?(NSEvent.modifierFlags.contains(.option))
    }
  }

  func makeNSView(context: Context) -> Handle { Handle() }
  func updateNSView(_ view: Handle, context: Context) { view.source = self }
}
