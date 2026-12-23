import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import VideoStudio

extension PointerTrack {
  package func arrow() -> CGImage? {
    guard
      let c = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    c.translateBy(x: 0, y: CGFloat(size))
    c.scaleBy(x: CGFloat(size) / 42, y: -CGFloat(size) / 42)
    c.move(to: CGPoint(x: 2, y: 2))
    for (x, y) in [(4, 34), (12, 26), (19, 40), (26, 36), (19, 23), (31, 22)] {
      c.addLine(to: CGPoint(x: x, y: y))
    }
    c.closePath()
    c.setLineJoin(.round)
    c.setLineWidth(2)
    c.setFillColor(gray: 0.04, alpha: 1)
    c.setStrokeColor(gray: 1, alpha: 1)
    c.drawPath(using: .fillStroke)
    return c.makeImage()
  }

  /// Short generated relative names keep user paths out of the filter grammar.
  func writeLayer(settings: RenderSettings, pixels: CGSize, rate: Double) throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    do {
      let png = directory.appendingPathComponent("pointer.png")
      guard let image = arrow(),
        let destination = CGImageDestinationCreateWithURL(
          png as CFURL, UTType.png.identifier as CFString, 1, nil)
      else { throw CocoaError(.fileWriteUnknown) }
      CGImageDestinationAddImage(destination, image, nil)
      guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
      var commands = ""
      var previous = ""
      let fps = rate.isFinite && rate > 0 ? min(60, rate) : 30
      let duration = settings.end - settings.start
      for frame in 0..<Int(ceil(duration * fps)) {
        let t = Double(frame) / fps
        let point = position(settings.start + t, start: settings.start, end: settings.end)
        let x = point.map { Int(($0.x * pixels.width).rounded()) } ?? -size
        let y = point.map { Int(($0.y * pixels.height).rounded()) } ?? -size
        let change = "overlay@pointer x \(x), overlay@pointer y \(y);"
        if change != previous {
          commands += "\(max(0,t-0.0001)) \(change)\n"
          previous = change
        }
      }
      try commands.write(
        to: directory.appendingPathComponent("positions.txt"), atomically: true, encoding: .utf8)
      return directory
    } catch {
      try? FileManager.default.removeItem(at: directory)
      throw error
    }
  }
}
