import Sharing
import SwiftUI

// Only the pixels in this window are eligible for transfer. Creating a window has no side effects.
@MainActor struct AITransfer {
  let image: CGImage
  let store: any CaptureTokenStore
  let scale: CGFloat

  init(image: CGImage, store: any CaptureTokenStore, scale: CGFloat = 1) {
    self.image = image
    self.store = store
    self.scale = scale
  }

  var png: Data? { image.pngData(scale: scale) }

  func copy(to board: NSPasteboard, instruction: String?) throws -> String? {
    guard let data = png else { throw CocoaError(.fileWriteUnknown) }
    guard let instruction else {
      board.clearContents()
      guard board.setData(data, forType: .png) else { throw CocoaError(.fileWriteUnknown) }
      return nil
    }
    let token = try store.share(data)
    let prompt = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
    let request =
      L("Use read_capture with token %@.", token) + (prompt.isEmpty ? "" : "\n" + prompt)
    board.clearContents()
    guard board.setString(request, forType: .string) else {
      store.revoke(token)
      throw CocoaError(.fileWriteUnknown)
    }
    let store = store
    DispatchQueue.main.asyncAfter(deadline: .now() + CaptureToken.lifetime) { store.revoke(token) }
    return token
  }
}
