import AppKit
import ImageEditing
import UniformTypeIdentifiers

// Only raster data and scalar drawing properties cross the document boundary.
@propertyWrapper struct ProjectBitmap: Codable, Equatable {
  var wrappedValue: NSImage?
  init(wrappedValue: NSImage?) { self.wrappedValue = wrappedValue }

  func encode(to encoder: Encoder) throws {
    var values = encoder.unkeyedContainer()
    if let image = wrappedValue {
      guard let png = image.cgImage(forProposedRect: nil, context: nil, hints: nil)?.pngData()
      else { throw CocoaError(.fileWriteUnknown) }
      try values.encode(image.size)
      try values.encode(png)
    }
  }

  init(from decoder: Decoder) throws {
    var values = try decoder.unkeyedContainer()
    if values.isAtEnd { return }
    let size = try values.decode(CGSize.self)
    let data = try values.decode(Data.self)
    guard (0.01...200000).contains(size.width), (0.01...200000).contains(size.height),
      let source = CGImageSourceCreateWithData(data as CFData, nil),
      CGImageSourceGetType(source) as String? == UTType.png.identifier,
      let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let w = metadata[kCGImagePropertyPixelWidth] as? Int,
      let h = metadata[kCGImagePropertyPixelHeight] as? Int,
      h > 0, w > 0, w <= 65_000_000 / h,
      let image = NSImage(captureData: data, scale: CGFloat(w) / size.width)
    else { throw CocoaError(.fileReadCorruptFile) }
    image.size = size
    wrappedValue = image
  }
}

@propertyWrapper struct ProjectInk: Codable, Equatable {
  var wrappedValue: NSColor
  init(wrappedValue: NSColor) { self.wrappedValue = wrappedValue }
  func encode(to encoder: Encoder) throws {
    guard let c = wrappedValue.usingColorSpace(.sRGB) else { throw CocoaError(.fileWriteUnknown) }
    try [c.redComponent, c.greenComponent, c.blueComponent, c.alphaComponent].encode(to: encoder)
  }
  init(from decoder: Decoder) throws {
    let c = try [CGFloat](from: decoder)
    guard c.count == 4, c.allSatisfy({ $0.isFinite }) else { throw CocoaError(.fileReadCorruptFile) }
    wrappedValue = NSColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: c[3])
  }
}

struct ImageProject: Codable {
  let version: Int
  @ProjectBitmap var source: NSImage?
  @ProjectBitmap var wallpaper: NSImage?
  let marks: [Mark]
  let coverage: MaskCoverage
  let originalFrame: CGRect?
  let palette, alignment: Int
  let padding, radius, shadow: Double

  @MainActor init(_ canvas: Canvas) {
    canvas.finishText()
    version = 1
    source = canvas.source
    marks = canvas.marks
    coverage = canvas.coverage
    originalFrame = canvas.originalFrame
    let b = canvas.backdrop
    wallpaper = b.wallpaper.map { NSImage(cgImage: $0, size: .zero) }
    palette = b.palette
    alignment = b.alignment
    padding = b.padding
    radius = b.radius
    shadow = b.shadow
  }

  @MainActor func editor(_ router: any EditorRouting) throws -> Editor {
    func valid(_ point: CGPoint) -> Bool { abs(point.x) <= 500000 && abs(point.y) <= 500000 }
    func box(_ rect: CGRect) -> Bool {
      valid(rect.origin) && valid(CGPoint(x: rect.maxX, y: rect.maxY)) && !rect.isEmpty
    }
    guard version == 1, let source, (0.01...100).contains(source.pixelScale),
      Backdrop.colors.indices.contains(palette), (0...8).contains(alignment),
      [padding, radius, shadow].allSatisfy({ (0...100).contains($0) }),
      originalFrame.map(box) ?? true, Set(marks.map(\.id)).count == marks.count,
      marks.allSatisfy({ mark in
        valid(mark.a) && valid(mark.b) && valid(mark.bend) && valid(mark.sampleOrigin)
          && mark.points.allSatisfy(valid) && mark.textRegions.allSatisfy(box)
          && mark.relatedText.allSatisfy(box) && (0.01...100).contains(mark.weight)
          && (1...200).contains(mark.filterLevel ?? 1)
          && (2...80).contains(mark.fill.blockSize) && (2...80).contains(mark.fill.blurRadius)
          && mark.tool != .copyArea
          && (mark.areaCopy.map { copy in
            mark.tool == .image && ShapeAppearance.levels.contains(copy.effect.level)
              && (copy.effect.style == .none || copy.original != nil)
          } ?? true)
          && (mark.tool != .image || mark.effect != nil)
      })
    else { throw CocoaError(.fileReadCorruptFile) }
    let editor = Editor(source, router: router)
    editor.canvas.coverage = coverage
    editor.canvas.originalFrame = originalFrame
    editor.canvas.marks = marks
    editor.state.backdrop = Backdrop(
      wallpaper: wallpaper?.cgImage(forProposedRect: nil, context: nil, hints: nil),
      palette: palette, padding: padding, radius: radius, shadow: shadow, alignment: alignment)
    editor.choose(.select)
    return editor
  }
}

extension Editor {
  func saveImageProject() {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [UTType(filenameExtension: "recorteimage")!]
    panel.nameFieldStringValue = baseName() + ".recorteimage"
    panel.message = L("Projects include the original, even under masks. Share a PNG instead.")
    panel.beginSheetModal(for: self) { response in
      guard response == .OK, let url = panel.url else { return }
      do {
        try PropertyListEncoder().encode(ImageProject(self.canvas)).write(to: url, options: .atomic)
      } catch { NSApp.presentError(error) }
    }
  }
}

extension AppController {
  func openImageProject(_ url: URL) {
    do {
      let data = try Data(contentsOf: url, options: .mappedIfSafe)
      let project = try PropertyListDecoder().decode(ImageProject.self, from: data)
      presentWindow(try project.editor(self))
    } catch { NSApp.presentError(error) }
  }
}
