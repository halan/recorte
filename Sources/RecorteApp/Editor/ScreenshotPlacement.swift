import SwiftUI

/// Positions are in document points with a bottom-left origin. Keep the seams on
/// physical pixels even when the two screenshots came from different displays.
enum ScreenshotPlacement: String, CaseIterable {
  case overlay = "Overlay", left = "Attach left", above = "Attach above"
  case below = "Attach below", right = "Attach right"

  func layout(base: CGSize, addition: CGSize, scale: CGFloat, center: CGPoint) -> ScreenshotLayout {
    func aligned(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
    let ratio =
      self == .overlay
      ? min(1, base.width / addition.width, base.height / addition.height) : 1
    let w = max(1 / scale, aligned(addition.width * ratio))
    let h = max(1 / scale, aligned(addition.height * ratio))
    var original = CGRect(origin: .zero, size: base)
    var extra = CGRect(x: 0, y: 0, width: w, height: h)
    switch self {
    case .overlay:
      extra.origin.x = max(0, min(base.width - w, aligned(center.x - w / 2)))
      extra.origin.y = max(0, min(base.height - h, aligned(center.y - h / 2)))
    case .above, .below:
      original.origin.x = max(0, aligned((w - base.width) / 2))
      extra.origin.x = max(0, aligned((base.width - w) / 2))
      if self == .above { extra.origin.y = base.height } else { original.origin.y = h }
    case .left, .right:
      original.origin.y = max(0, aligned((h - base.height) / 2))
      extra.origin.y = max(0, aligned((base.height - h) / 2))
      if self == .left { original.origin.x = w } else { extra.origin.x = base.width }
    }
    return ScreenshotLayout(original: original, extra: extra)
  }
}

struct ScreenshotLayout {
  let original, extra: CGRect
  var size: CGSize { original.union(extra).size }
}

extension Editor {
  @discardableResult
  func placeScreenshot(_ image: NSImage, at point: CGPoint? = nil, target: ScreenshotPlacement? = nil) -> Bool
  {
    // The open panel can still be attached during its completion callback.
    // Gate presentation and external drops, never the accepted result.
    guard state.scrollEdit == nil, !canvas.dragging,
      image.isValid, image.size.width > 0, image.size.height > 0
    else { return false }
    canvas.finishText()
    let size = canvas.source.size
    let side = target ?? canvas.dropSide(at: point)
    return insertScreenshot(
      image,
      layout: side.layout(
        base: size, addition: image.size, scale: canvas.imageScale,
        center: point ?? CGPoint(x: size.width / 2, y: size.height / 2)))
  }

  @discardableResult
  func insertScreenshot(_ image: NSImage, layout: ScreenshotLayout) -> Bool {
    guard canvas.addImage(image, layout: layout) else {
      // Let AppKit complete the rejected drag before presenting a modal alert.
      DispatchQueue.main.async { info(L("Check the overlap and image dimensions.")) }
      return false
    }
    state.privacy = nil
    state.sidebar = false
    state.inspectorVisible = true
    choose(.select)
    layoutInspector()
    canvas.selected = canvas.marks.count - 1
    canvas.needsDisplay = true
    return true
  }
}

extension Canvas {
  /// A rejected drop must leave both the document and its undo stack untouched.
  func addImage(_ image: NSImage, layout: ScreenshotLayout) -> Bool {
    let box = layout.extra.offsetBy(dx: -layout.original.minX, dy: -layout.original.minY)
    guard canRender(box.union(CGRect(origin: .zero, size: source.size))) else { return false }
    let before = snapshot
    marks.append(Mark(tool: .image, a: box.origin, b: CGPoint(x: box.maxX, y: box.maxY), effect: image))
    guard fitImages() else {
      marks = before.marks
      return false
    }
    history.checkpoint(before)
    return true
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard let editor = window as? Editor, editor.state.scrollEdit == nil,
      editor.attachedSheet == nil, !dragging,
      sender.draggingSourceOperationMask.contains(.copy),
      NSImage.canInit(with: sender.draggingPasteboard)
        || sender.draggingPasteboard.availableType(from: [.fileURL, .png]) != nil
    else { return [] }
    return draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    let p = convert(sender.draggingLocation, from: nil)
    dropHint = dropSide(at: CGPoint(x: (p.x - area.minX) / zoom, y: (p.y - area.minY) / zoom))
    return .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) { dropHint = nil }
  override func draggingEnded(_ sender: NSDraggingInfo) { dropHint = nil }

  func dropSide(at point: CGPoint?) -> ScreenshotPlacement {
    guard expandsImages else { return .overlay }
    guard let point else { return .below }
    guard objectSnapEnabled, !NSEvent.modifierFlags.contains(.option)
    else { return .overlay }
    return ScreenshotPlacement.nearest(point, size: source.size, zoom: zoom)
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    defer { dropHint = nil }
    guard let editor = window as? Editor, draggingEntered(sender) == .copy else { return false }
    let board = sender.draggingPasteboard
    let image =
      board.data(forType: .png).flatMap { NSImage(data: $0) }
      ?? NSImage(pasteboard: board)
      ?? board.string(forType: .fileURL).flatMap { URL(string: $0) }
      .flatMap { $0.isFileURL ? NSImage(contentsOf: $0) : nil }
    guard let image, image.isValid else { return false }
    let p = convert(sender.draggingLocation, from: nil)
    let center = CGPoint(x: (p.x - area.minX) / zoom, y: (p.y - area.minY) / zoom)
    // A successful drop may dismiss the only preview of this capture.
    return editor.placeScreenshot(image, at: center, target: dropHint)
  }
}
