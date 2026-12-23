import Foundation

/// Approved regions are independent of the marks used to cover them.
/// Geometry and opaque identifiers are sufficient. No OCR strings are retained.
package struct MaskCoverage: Codable, Sendable {
  package struct Target: Codable, Sendable {
    package let id: UUID
    package let region: CGRect
    package let owner: UUID?
  }

  private var targets: [Target] = []
  package init() {}

  package mutating func protect(_ box: CGRect, id: UUID = UUID(), owner: UUID? = nil) {
    guard !box.isEmpty, !box.isInfinite else { return }
    targets.removeAll { $0.id == id }
    targets.append(Target(id: id, region: box, owner: owner))
  }

  package mutating func dismiss(_ ids: Set<UUID>) {
    targets.removeAll { ids.contains($0.id) }
  }

  package mutating func translateDocument(x: CGFloat, y: CGFloat) {
    targets = targets.map { target in
      guard target.owner == nil else { return target }
      return Target(id: target.id, region: target.region.offsetBy(dx: x, dy: y), owner: nil)
    }
  }

  /// Image-owned targets use normalized coordinates and follow moves and resizes.
  package func pending(covers: [CGRect], images: [UUID: CGRect], output: CGRect) -> [Target] {
    targets.compactMap { target in
      var box = target.region
      if let owner = target.owner {
        guard let frame = images[owner] else { return nil }
        box = box.applying(
          CGAffineTransform(translationX: frame.minX, y: frame.minY)
            .scaledBy(x: frame.width, y: frame.height))
      }
      box = box.intersection(output)
      guard !box.isEmpty, !covers.contains(where: { $0.contains(box) }) else { return nil }
      return Target(id: target.id, region: box, owner: target.owner)
    }
  }
}
