import Capture
import CoreGraphics
import Foundation
import ImageIO
import MacAdapters
import Testing
import UniformTypeIdentifiers

@Test func screenCaptureArgumentsKeepDisplayCoordinatesAndOptions() {
  let service = SystemScreenCapture()
  let box = CGRect(x: -310, y: 25, width: 300, height: 200)
  let request = CaptureRequest(target: .region(box), delay: 3, showPointer: true)
  #expect(service.arguments(for: request) == ["-R-310,25,300,200", "-x", "-T3", "-C"])
  #expect(service.arguments(for: .init(target: .display(2), sound: true)) == ["-D2"])
  #expect(service.arguments(for: .init(target: .allDisplays(2))) == ["-x"])
  #expect(
    service.arguments(for: .init(target: .window(omitShadow: true))) == ["-i", "-w", "-o", "-x"])
}

@Test func fractionalRetinaRegionKeepsEverySelectedPixelAndNothingElse() throws {
  let service = SystemScreenCapture()
  let box = CGRect(x: -11.5, y: 25.5, width: 9.5, height: 7)
  let request = CaptureRequest(target: .region(box))
  #expect(service.arguments(for: request) == ["-R-12,25,10,8", "-x"])
  let ctx = try #require(
    CGContext(
      data: nil, width: 20, height: 16, bitsPerComponent: 8,
      bytesPerRow: 80, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  ctx.setFillColor(gray: 0, alpha: 1)
  ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 16))
  ctx.setFillColor(gray: 1, alpha: 1)
  ctx.fill(CGRect(x: 1, y: 1, width: 19, height: 14))
  let data = NSMutableData()
  let destination = try #require(
    CGImageDestinationCreateWithData(
      data,
      UTType.png.identifier as CFString, 1, nil))
  let original = try #require(ctx.makeImage())
  CGImageDestinationAddImage(destination, original, nil)
  #expect(CGImageDestinationFinalize(destination))
  let trimmed = try service.trimRegion(data as Data, to: box)
  let source = try #require(CGImageSourceCreateWithData(trimmed as CFData, nil))
  let result = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
  #expect(result.width == 19 && result.height == 14)
  let pixels = try #require(
    CGContext(
      data: nil, width: 19, height: 14, bitsPerComponent: 8,
      bytesPerRow: 19, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
  pixels.draw(result, in: CGRect(x: 0, y: 0, width: 19, height: 14))
  let values = try #require(pixels.data).assumingMemoryBound(to: UInt8.self)
  #expect((0..<(19 * 14)).allSatisfy { values[$0] == 255 })
}

@Test func timedWindowUsesTheChosenWindowWithoutAnotherPromptOrDelay() {
  for flat in [true, false] {
    let target = CaptureTarget.selectedWindow(id: 77, frame: .zero, omitShadow: flat)
    let arguments = SystemScreenCapture().arguments(for: CaptureRequest(target: target))
    #expect(arguments == (flat ? ["-l", "77", "-o", "-x"] : ["-l", "77", "-x"]))
  }
}
