import SwiftUI
import UniformTypeIdentifiers

/// Keep the inputs untouched and publish a complete directory in one rename.
func writeCollection(in parent: URL, name: String, build: (URL) throws -> Void) throws -> URL {
  let fm = FileManager.default
  let id = UUID().uuidString
  let staging = parent.appendingPathComponent("." + id)
  try fm.createDirectory(
    at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
  defer { try? fm.removeItem(at: staging) }
  try build(staging)
  let destination = parent.appendingPathComponent(name + "-" + id.prefix(8))
  try fm.moveItem(at: staging, to: destination)
  return destination
}

@MainActor func outputDirectory() -> URL? {
  let panel = NSOpenPanel()
  panel.canChooseDirectories = true
  panel.canChooseFiles = false
  panel.canCreateDirectories = true
  return panel.runModal() == .OK ? panel.url : nil
}

struct BatchStyle {
  var width = 1280
  var padding = 8.0
  var palette = 0
  var radius = 3.0

  func transform(_ input: CGImage) throws -> Data {
    let w = min(input.width, width == 0 ? input.width : width)
    let h = max(1, Int((Double(w) * Double(input.height) / Double(input.width)).rounded()))
    guard w > 0, w <= 65_000_000 / h,
      let context = CGContext(
        data: nil, width: w, height: h,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    context.interpolationQuality = .high
    context.draw(input, in: CGRect(x: 0, y: 0, width: w, height: h))
    let frame = Backdrop(palette: palette, padding: padding, radius: radius, shadow: 0)
    guard let image = context.makeImage(), let data = frame.pixels(image)?.pngData()
    else { throw CocoaError(.fileWriteUnknown) }
    return data
  }

  func export(_ inputs: [URL], to directory: URL) throws -> URL {
    try writeCollection(in: directory, name: "Recorte") { folder in
      for (index, url) in inputs.enumerated() {
        try Task.checkCancellation()
        try autoreleasepool {
          guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let w = properties[kCGImagePropertyPixelWidth] as? Int,
            let h = properties[kCGImagePropertyPixelHeight] as? Int, h > 0, w > 0, w <= 65_000_000 / h,
            let image = CGImageSourceCreateThumbnailAtIndex(
              source, 0,
              [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(w, h),
              ] as CFDictionary)
          else { throw CocoaError(.fileReadCorruptFile) }
          let name = "\(index+1)-" + url.deletingPathExtension().lastPathComponent + ".png"
          try transform(image).write(to: folder.appendingPathComponent(name))
        }
      }
    }
  }
}

struct BatchPanel: View {
  let inputs: [URL]
  @State private var style = BatchStyle()
  @State private var work: Task<Void, Never>?
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label(L("%ld images", inputs.count), systemImage: "photo.stack").font(.headline)
      Form {
        Picker(L("Width"), selection: $style.width) {
          Text(L("Original size")).tag(0)
          ForEach([640, 960, 1280, 1920], id: \.self) { Text("≤ \($0) px").tag($0) }
        }
        Picker(L("Background"), selection: $style.palette) {
          ForEach([0, 1, 2, 3, 4, 5], id: \.self) { i in
            Text([L("Indigo"), L("Pink"), L("Teal"), L("Black"), L("White"), L("Transparent")][i]).tag(i)
          }
        }
        Slider(value: $style.padding, in: 0...40, step: 1) {
          Text(L("Padding") + " · \(Int(style.padding))%")
        }
        Slider(value: $style.radius, in: 0...25, step: 1) { Text(L("Radius") + " · \(Int(style.radius))%") }
      }.disabled(work != nil)
      HStack {
        Spacer()
        if let work {
          ProgressView().controlSize(.small)
          Button(L("Cancel")) { work.cancel() }
        } else {
          Button(L("Export…")) {
            guard let folder = outputDirectory() else { return }
            work = Task { [style] in
              defer { work = nil }
              let job = Task.detached { try style.export(inputs, to: folder) }
              do {
                let result = try await withTaskCancellationHandler {
                  try await job.value
                } onCancel: {
                  job.cancel()
                }
                NSWorkspace.shared.activateFileViewerSelecting([result])
              } catch is CancellationError {} catch { NSApp.presentError(error) }
            }
          }.keyboardShortcut(.defaultAction)
        }
      }
    }.padding(20).frame(width: 410).onDisappear { work?.cancel() }
  }
}

extension AppController {
  func batchEdit() {
    NSApp.activate(ignoringOtherApps: true)
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.allowsMultipleSelection = true
    if panel.runModal() == .OK {
      presentWindow(host(BatchPanel(inputs: panel.urls), L("Batch editor…")))
    }
  }
}

extension Editor {
  func bugReport(_ data: Data) {
    let app = router?.library
    let name = app?.identify(canvas.source).flatMap { app?.index[$0]?.application } ?? ""
    let report = NSTextView(frame: CGRect(x: 0, y: 0, width: 425, height: 235))
    report.isRichText = false
    report.font = .systemFont(ofSize: 13)
    report.string = """
      # \(L("Bug report…"))

      \(L("Application")) · \(name)
      macOS · \(ProcessInfo.processInfo.operatingSystemVersionString)
      Recorte · \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")

      ## \(L("Steps to reproduce"))
      1.

      ## \(L("Expected result"))

      ## \(L("Actual result"))
      """
    let prompt = NSAlert()
    prompt.messageText = L("Bug report…")
    let scroll = NSScrollView(frame: report.frame)
    scroll.hasVerticalScroller = true
    report.isVerticallyResizable = true
    report.maxSize.height = .greatestFiniteMagnitude
    scroll.documentView = report
    prompt.accessoryView = scroll
    prompt.addButton(withTitle: L("Export…"))
    prompt.addButton(withTitle: L("Cancel"))
    guard prompt.runModal() == .alertFirstButtonReturn, let directory = outputDirectory() else { return }
    do {
      let url = try exportReport(report.string, data: data, to: directory)
      NSWorkspace.shared.activateFileViewerSelecting([url])
    } catch { NSApp.presentError(error) }
  }
}

func exportReport(_ body: String, data: Data, to directory: URL) throws -> URL {
  try writeCollection(in: directory, name: "Report") { folder in
    try data.write(to: folder.appendingPathComponent("image.png"))
    try (body + "\n\n![Screenshot](image.png)\n")
      .write(to: folder.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
  }
}
