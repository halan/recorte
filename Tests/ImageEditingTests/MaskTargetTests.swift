import Foundation
import ImageEditing
import Testing

@Test func emailHoverSpansTheWholeAddressAndFindsOnlyExactMatches() throws {
  let size = CGSize(width: 620, height: 180)
  var builder = MaskTargets.Builder(size: size)
  let addresses = ["Alex+test@example.org", "alex+test @ example.org", "alex@example.org"]
  for (index, address) in addresses.enumerated() {
    let line = "From: " + address
    let target = try #require(line.range(of: address))
    builder.addLine(line, groups: [target]) { range in
      let r = NSRange(range, in: line)
      return CGRect(x: r.location * 10, y: 20 + index * 50, width: r.length * 10, height: 20)
    }
  }
  let hits = builder.build()
  let address = try #require(hits.hit(at: CGPoint(x: 100, y: 30)))
  #expect(address.sensitive)
  #expect(address.box.minX == 57 && address.box.maxX == CGFloat(63 + addresses[0].count * 10))
  #expect(address.matches.count == 1 && address.matches[0].midY == 80)
  #expect(address == hits.hit(at: CGPoint(x: 255, y: 30)))
  let label = try #require(hits.hit(at: CGPoint(x: 22, y: 30)))
  #expect(!label.sensitive && label.matches.count == 2)
  #expect(hits.hit(at: CGPoint(x: 560, y: 30)) == nil)
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func manualMaskAtFractionalZoomKeepsTheIntendedSourcePixels(scale: CGFloat) {
  let start = CGPoint(x: CGFloat(542).nextDown, y: CGFloat(204).nextDown)
  let origin = MaskGeometry.dragOrigin(start, scale: scale)
  let box = CGRect(origin: origin, size: CGSize(width: 733 - origin.x, height: 278 - origin.y))
  let size = CGSize(width: 812, height: 414)
  #expect(MaskGeometry.cover(box, size: size, scale: scale) == CGRect(x: 542, y: 204, width: 191, height: 74))
  let fractional = CGPoint(x: 541.99, y: 203.98)
  #expect(MaskGeometry.dragOrigin(fractional, scale: scale) == fractional)
}

@Test func maskSelectionIsBoundedAndKeepsWholeEdgePixels() {
  let size = CGSize(width: 300, height: 180)
  let outer = MaskGeometry.cover(
    CGRect(x: -1.4, y: 2.8, width: 24.1, height: 10.4),
    size: size, scale: 2)
  #expect(outer == CGRect(x: 0, y: 2.5, width: 23, height: 11))
  #expect(
    MaskGeometry.cover(CGRect(x: 310, y: 10, width: 10, height: 10), size: size, scale: 2) == nil)
  let group = [
    CGRect(x: 45, y: 25, width: 110, height: 40), CGRect(x: 205, y: 148, width: 65, height: 20),
  ]
  #expect(
    MaskGeometry.translation(of: group, by: CGPoint(x: 500, y: -700), size: size)
      == CGPoint(x: 30, y: -25))
  #expect(
    MaskGeometry.translation(of: group, by: CGPoint(x: -500, y: 90), size: size)
      == CGPoint(x: -45, y: 12))
}
