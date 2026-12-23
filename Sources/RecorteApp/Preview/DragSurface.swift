import SwiftUI

struct DragSurface: NSViewRepresentable {
  let edit: () -> Void
  final class Handle: NSView {
    var edit: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
      if event.clickCount == 2 {
        edit?()
      } else {
        NSCursor.closedHand.set()
        window?.performDrag(with: event)
      }
    }
    override func scrollWheel(with event: NSEvent) { window?.scrollWheel(with: event) }
  }
  func makeNSView(context: Context) -> Handle { Handle() }
  func updateNSView(_ view: Handle, context: Context) { view.edit = edit }
}
