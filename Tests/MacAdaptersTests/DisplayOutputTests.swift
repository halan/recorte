import AppKit
import Foundation
import Testing

@testable import MacAdapters

@Test func displayOutputOrderIsAtomic() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: folder) }
  let files = ["left", "center", "right"].map { folder.appendingPathComponent($0) }
  let images = try (1...3).map { width in
    let rep = try #require(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: 2,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    return try #require(rep.representation(using: .png, properties: [:]))
  }
  try images[0].write(to: files[0])
  try images[2].write(to: files[2])
  #expect(throws: (any Error).self) { try SystemScreenCapture.readOutputs(files) }
  #expect(try SystemScreenCapture.readOutputs([files[1]]).isEmpty)
  try Data().write(to: files[1])
  #expect(throws: (any Error).self) { try SystemScreenCapture.readOutputs(files) }
  try Data([2]).write(to: files[1])
  #expect(throws: (any Error).self) { try SystemScreenCapture.readOutputs(files) }
  try images[1].write(to: files[1])
  #expect(try SystemScreenCapture.readOutputs(files) == images)
}
