import AppKit
import Foundation
import ImageEditing
import MacAdapters

/// Validate both packaged tables and the active language without opening any windows.
func testLocalization() {
  func table(_ language: String, _ name: String) -> [String: String] {
    let url = Bundle.main.resourceURL!.appendingPathComponent("\(language).lproj/\(name).strings")
    let data = try! Data(contentsOf: url)
    return try! PropertyListSerialization.propertyList(from: data, format: nil) as! [String: String]
  }
  let tokens = try! NSRegularExpression(pattern: "%(?:ld|@|%|.)")
  func placeholders(_ value: String) -> [String] {
    tokens.matches(in: value, range: NSRange(value.startIndex..., in: value)).map {
      (value as NSString).substring(with: $0.range)
    }
  }
  let language = Bundle.main.preferredLocalizations.first!
  for name in ["Localizable", "InfoPlist"] {
    let english = table("en", name)
    let localized = table(language, name)
    precondition(english.keys == localized.keys)
    for (key, source) in english {
      let translation = localized[key]!
      precondition(!translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
      precondition(placeholders(source) == placeholders(translation), key)
      let actual = Bundle.main.localizedString(forKey: key, value: nil, table: name)
      precondition(actual == translation, key)
    }
    print("\(name) · \(language) · \(english.count) keys OK")
  }
  precondition(L("%ld images", 20).contains("20"))
  precondition(L("Exported · %@", "example.png").contains("example.png"))
  print(L("Capture Area"))
}

@MainActor package func runBundleChecks() {
  testLocalization()
  // Test the packaged executable rather than a bundle looked up by name or identifier.
  let writer = AppDragHandle.draggingItem().item as! NSURL
  let file = writer.pasteboardPropertyList(forType: .fileURL) as! String
  let app = URL(string: file)!.resolvingSymlinksInPath()
  precondition(app.isFileURL && app.pathExtension == "app")
  precondition(app == Bundle.main.bundleURL.resolvingSymlinksInPath())
  precondition(
    Bundle(url: app)?.executableURL?.resolvingSymlinksInPath()
      == Bundle.main.executableURL?.resolvingSymlinksInPath())
  print("Permission drag targets this application bundle OK")
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 120, pixelsHigh: 80, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 480, bitsPerPixel: 32)!
  memset(bitmap.bitmapData!, 255, 480 * 80)
  let sample = NSImage(size: NSSize(width: 120, height: 80))
  sample.addRepresentation(bitmap)
  let canvas = Canvas(sample)
  canvas.marks = [
    Mark(
      tool: .rectangle, a: CGPoint(x: 10, y: 10), b: CGPoint(x: 100, y: 60), color: .black,
      fill: ShapeAppearance(style: .solid))
  ]
  let result = NSBitmapImageRep(data: canvas.png()!)!
  precondition(
    result.colorAt(x: result.pixelsWide / 2, y: result.pixelsHigh / 2)!.brightnessComponent < 0.01)
  precondition(result.colorAt(x: 1, y: 1)!.brightnessComponent > 0.99)
  print("PNG OK")
  var marker = Mark(
    tool: .highlighter, a: CGPoint(x: 15, y: 40), b: CGPoint(x: 110, y: 40), color: .yellow)
  marker.textRegions = [CGRect(x: 15, y: 35, width: 95, height: 12)]
  canvas.marks.append(marker)
  let highlighted = NSBitmapImageRep(data: canvas.png()!)!
  precondition(highlighted.colorAt(x: 50, y: 40)!.brightnessComponent < 0.01)
  let band = highlighted.colorAt(x: 106, y: 40)!.usingColorSpace(.sRGB)!
  precondition(band.redComponent > 0.85 && band.blueComponent < 0.65)
  precondition(highlighted.colorAt(x: 114, y: 40)!.usingColorSpace(.sRGB)!.blueComponent > 0.99)
  print("Text marker contrast and clipping OK")
  canvas.marks = []
  for style in [AnnotationStyle.standard, .openArrow, .solidArrow] {
    canvas.marks = [
      Mark(
        tool: .arrow, a: CGPoint(x: 12, y: 15), b: CGPoint(x: 100, y: 60), color: .red, style: style
      )
    ]
    precondition(canvas.png() != nil)
  }
  canvas.marks = [
    Mark(tool: .blackout, a: CGPoint(x: 30, y: 20), b: CGPoint(x: 80, y: 60), color: .white)
  ]
  let hidden = NSBitmapImageRep(data: canvas.png()!)!
  precondition(hidden.colorAt(x: 40, y: 40)!.brightnessComponent < 0.01)
  canvas.checkpoint()
  canvas.marks[0].translate(45, 0)
  precondition(canvas.history.undo(canvas.snapshot)?.marks[0].a.x == 30 && canvas.marks[0].a.x == 75)
  let bg = Backdrop(palette: 5, padding: 10, radius: 5, shadow: 0)
  let out = bg.pixels(hidden.cgImage!)!
  precondition(out.width == 136 && out.height == 96)
  precondition(NSBitmapImageRep(cgImage: out).colorAt(x: 0, y: 0)!.alphaComponent == 0)
  print("Arrow styles, blackout, move history and background OK")
  do {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let first = try saveUniquePNG(canvas.png()!, folder: dir, name: "shot")
    let second = try saveUniquePNG(canvas.png()!, folder: dir, name: "shot")
    precondition(first != second && second.lastPathComponent == "shot (2).png")
    print("Unique PNG filenames OK")
  } catch { fatalError(error.localizedDescription) }
}
