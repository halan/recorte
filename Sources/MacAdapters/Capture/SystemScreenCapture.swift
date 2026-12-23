import Capture
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

package struct SystemScreenCapture: ScreenCapturing {
  package init() {}

  package func arguments(for request: CaptureRequest) -> [String] {
    var arguments = [String]()
    switch request.target {
    case .region(let requested):
      // screencapture accepts integer points. Include every selected pixel, even on
      // a secondary display with a negative origin, then trim to the exact boundaries.
      let box = requested.integral
      arguments.append(
        "-R"
          + [box.minX, box.minY, box.width, box.height].map { String(Int($0)) }.joined(
            separator: ","))
    case .window(let omitShadow):
      arguments = ["-i", "-w"]
      if omitShadow { arguments.append("-o") }
    case .selectedWindow(let id, _, let omitShadow):
      arguments = ["-l", String(id)]
      if omitShadow { arguments.append("-o") }
    case .display(let number): arguments = ["-D\(max(1, number))"]
    case .launcher(let windowID): arguments = ["-o", "-l", String(windowID)]
    case .allDisplays: break
    }
    if !request.sound { arguments.append("-x") }
    if request.delay > 0 { arguments.append("-T\(request.delay)") }
    if request.showPointer { arguments.append("-C") }
    return arguments
  }

  package func capture(_ request: CaptureRequest) throws -> [Data] {
    let files = FileManager.default
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try files.createDirectory(
      at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? files.removeItem(at: folder) }
    let urls: [URL]
    if case .allDisplays(let count) = request.target {
      urls = (1...max(1, count)).map { folder.appendingPathComponent("screen-\($0).png") }
    } else {
      urls = [folder.appendingPathComponent("capture.png")]
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    process.arguments = arguments(for: request) + urls.map(\.path)
    try process.run()
    process.waitUntilExit()
    let images = try Self.readOutputs(urls)
    guard case .region(let box) = request.target, box != box.integral else { return images }
    return try images.map { try trimRegion($0, to: box) }
  }

  static func readOutputs(_ urls: [URL]) throws -> [Data] {
    // A cancelled interactive window has no output. Never collapse holes in
    // a display batch, since each slot carries its own scale and frame.
    if urls.count == 1, let url = urls.first, !FileManager.default.fileExists(atPath: url.path) { return [] }
    return try urls.map { url in
      let data = try Data(contentsOf: url)
      guard !data.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
      if urls.count > 1 {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          CGImageSourceGetStatus(source) == .statusComplete,
          CGImageSourceCreateImageAtIndex(
            source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) != nil,
          CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else { throw CocoaError(.fileReadCorruptFile) }
      }
      return data
    }
  }

  package func trimRegion(_ data: Data, to box: CGRect) throws -> Data {
    let outer = box.integral
    guard !box.isEmpty, let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { throw CocoaError(.fileReadCorruptFile) }
    let sx = CGFloat(image.width) / outer.width
    let sy = CGFloat(image.height) / outer.height
    let x = ((box.minX - outer.minX) * sx).rounded()
    let y = ((box.minY - outer.minY) * sy).rounded()
    let right = ((box.maxX - outer.minX) * sx).rounded()
    let bottom = ((box.maxY - outer.minY) * sy).rounded()
    let pixels = CGRect(x: x, y: y, width: right - x, height: bottom - y)
    let output = NSMutableData()
    guard let selected = image.cropping(to: pixels),
      let destination = CGImageDestinationCreateWithData(
        output, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, selected, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return output as Data
  }
}
