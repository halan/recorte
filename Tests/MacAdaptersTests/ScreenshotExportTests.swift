import CoreGraphics
import Foundation
import ImageIO
import MacAdapters
import Testing
import UniformTypeIdentifiers

@Test(arguments: [false, true]) func outputFilesKeepNativeResolutionUnlessRequested(jpeg: Bool)
  throws
{
  let id = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: id))
  defer { defaults.removePersistentDomain(forName: id) }
  let ctx = try #require(
    CGContext(
      data: nil, width: 50, height: 28, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.displayP3)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
  ctx.fill(CGRect(x: 0, y: 0, width: 50, height: 28))
  let image = try #require(ctx.makeImage())
  func decode(_ bytes: Data, type: UTType) throws -> CGImage {
    let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
    #expect(CGImageSourceGetType(source) as String? == type.identifier)
    return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
  }
  let native = try decode(ScreenshotExport(defaults: defaults).encode(image, scale: 2), type: .png)
  #expect(native.width == 50 && native.height == 28)
  defaults.set(jpeg, forKey: "captureJPEG")
  defaults.set(true, forKey: "export1x")
  defaults.set(true, forKey: "exportSRGB")
  let format = ScreenshotExport(defaults: defaults)
  let file = FileManager.default.temporaryDirectory.appendingPathComponent(id)
  try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: file) }
  let url = try format.save(image, scale: 2, folder: file, name: "shot")
  let second = try format.save(image, scale: 2, folder: file, name: "shot")
  #expect(second.lastPathComponent == (jpeg ? "shot (2).jpg" : "shot (2).png"))
  let scaled = try decode(Data(contentsOf: url), type: jpeg ? .jpeg : .png)
  #expect(scaled.width == 25 && scaled.height == 14)
  #expect(scaled.colorSpace?.name == CGColorSpace.sRGB)
  #expect(try decode(format.encode(image, scale: 1), type: format.type).width == 50)
}
