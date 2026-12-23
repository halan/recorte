#if DEBUG
  import AppKit
  import SwiftUI
  @testable import RecorteApp

  @MainActor
  func verifyCollection() async {
    let suite = "recorte.tests.collection." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(true, forKey: "history")
    defaults.set(5, forKey: "historyCapacity")
    let library = HistoryModel(defaults: defaults)
    let card = contactCard()
    let png = card.cgImage(forProposedRect: nil, context: nil, hints: nil)!.pngData()!
    let web = "https://example.org/mail?fixture=project#receipt"
    library.add(png, image: card, origin: CaptureDetails(application: "Safari", address: web))
    let first = library.identify(card)!
    checkUI(library.index[first]?.address == nil)
    defaults.set(true, forKey: "saveBrowserAddress")
    for (image, name) in [(markerSample(), "Notes"), (card, "Safari"), (markerSample(), "Preview")] {
      let bytes = image.cgImage(forProposedRect: nil, context: nil, hints: nil)!.pngData()!
      library.add(
        bytes, image: image, origin: CaptureDetails(application: name, address: name == "Safari" ? web : nil))
    }
    let id = library.identify(card)!
    await expectEventually("Search index completes local OCR") {
      library.index[id]?.pending == false
    }
    checkUI(library.index[id]?.matches("safari WORKSPACE receipt") == true)
    checkUI(library.index[id]?.matches("missing-word") == false)
    let copy = library.image(library.shots[1])!
    checkUI(library.identify(copy) == id)
    let window = host(
      Gallery(library: library, edit: { _ in }, overlay: { _ in }, pin: { _ in }), L("Collection"))
    window.setContentSize(CGSize(width: 896, height: 628))
    window.appearance = NSAppearance(named: .aqua)
    window.orderFront(nil)
    // Thumbnail decoding is asynchronous. Wait for ink in each fixture
    // instead of documenting blank placeholders after a fixed delay.
    await expectEventually("All four Collection thumbnails show content") {
      guard let view = window.contentView,
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
      else { return false }
      view.cacheDisplay(in: view.bounds, to: rep)
      let width = view.bounds.width
      let scale = CGFloat(rep.pixelsWide) / width
      func containsInk(_ column: Int, row: Int) -> Bool {
        let center = Int(width / 3 * (CGFloat(column) + 0.5))
        let top = row == 0 ? 145 : 397
        for y in stride(from: top, to: top + 110, by: 3) {
          for x in stride(from: center - 95, to: center + 95, by: 3) {
            if let color = rep.colorAt(x: Int(CGFloat(x) * scale), y: Int(CGFloat(y) * scale))?
              .usingColorSpace(.deviceRGB), color.alphaComponent > 0.9,
              color.redComponent < 0.7 && color.greenComponent < 0.7
            {
              return true
            }
          }
        }
        return false
      }
      return (0..<3).allSatisfy { containsInk($0, row: 0) } && containsInk(0, row: 1)
    }
    documentWindow(window, "collection")
    window.close()
    defaults.set(false, forKey: "saveBrowserAddress")
    defaults.set(true, forKey: "omitText")
    library.applyPolicy()
    checkUI(library.index[id]?.matches("safari") == true && library.index[id]?.matches("receipt") == false)
    checkUI(library.index[id]?.text == nil && library.index[id]?.address == nil)
    defaults.set(true, forKey: "omitMetadata")
    library.applyPolicy()
    checkUI(library.index[id] == CaptureDetails())
    library.trim(1)
    checkUI(library.identify(copy) == nil && library.index.count == 1)
    defaults.set(false, forKey: "omitText")
    defaults.set(false, forKey: "omitMetadata")
    library.add(png, image: card)
    defaults.set(true, forKey: "storeNothing")
    library.applyPolicy()
    library.add(png, image: card)
    try? await Task.sleep(for: .milliseconds(300))
    checkUI(library.shots.isEmpty && library.index.isEmpty && library.identify(card) == nil)
    logQA("Dynamic search, URL opt-in, field removal, eviction and late OCR cancellation OK")
  }
#endif
