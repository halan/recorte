import Capture
import CoreGraphics
import Foundation
import Testing

@Test func emptyComposition() {
  #expect(compositePixels([], vertical: true) == nil)
}

private func sample(_ offset: Int = 0, height: Int = 120, blank: Bool = false) -> CGImage {
  var pixels = Data()
  for y in offset..<(height + offset) {
    for x in 0..<64 {
      pixels.append(blank ? 0 : UInt8(truncatingIfNeeded: y * 73 + x * 31 + y * x))
    }
  }
  return CGImage(
    width: 64, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 64,
    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
    provider: CGDataProvider(data: pixels as CFData)!,
    decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}

@Test func scrollAlignment() {
  #expect(overlapRows(sample(), sample(40)) == 80)
  #expect(overlapRows(sample(), sample()) == 120)
}

@Test func rejectsAmbiguousFrames() {
  #expect(overlapRows(sample(blank: true), sample(blank: true)) == nil)
  #expect(overlapRows(sample(), sample(height: 119)) == nil)
  #expect(overlapRows(sample(height: 70), sample(height: 70)) == nil)
}

@Test func compositionDimensions() throws {
  let images = [sample(), sample(40)]
  let v = try #require(compositePixels(images, vertical: true, overlap: 80, padding: 5))
  #expect(v.width == 74 && v.height == 170)
  let h = try #require(compositePixels(images, vertical: false, overlap: 10))
  #expect(h.width == 118 && h.height == 120)
}

@Test func rejectsInvalidComposition() {
  #expect(compositePixels([sample()], vertical: true, padding: -1) == nil)
  #expect(compositePixels([sample()], vertical: true, padding: 5000) == nil)
  #expect(compositePixels([sample(), sample()], vertical: false, overlap: 64) == nil)
}

@Test func rotationRoundTrip() throws {
  let source = try #require(compositePixels([sample()], vertical: true))
  let turned = try #require(quarterTurn(source, clockwise: true))
  #expect(turned.width == source.height && turned.height == source.width)
  let restored = try #require(quarterTurn(turned, clockwise: false))
  let a = try #require(source.dataProvider?.data)
  let b = try #require(restored.dataProvider?.data)
  #expect((a as Data) == (b as Data))
}

@Test func retinaCropMatchesDisplayedPixels() throws {
  let img = sample()
  let crop = try #require(
    frozenSelection(
      img, box: CGRect(x: 6, y: 10, width: 20, height: 18),
      display: CGSize(width: 32, height: 60)))
  #expect(crop.width == 40 && crop.height == 36)
  let original = try #require(img.dataProvider?.data) as Data
  let pixels = try #require(crop.dataProvider?.data) as Data
  for row in 0..<36 {
    for col in 0..<40 {
      let offset = row * crop.bytesPerRow + col
      #expect(pixels[offset] == original[(64 + row) * 64 + 12 + col])
    }
  }
}
