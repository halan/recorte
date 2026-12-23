import Foundation

/// The index outlives the OCR task. It contains only image geometry, an opaque
/// per-image group number and a sensitivity flag. Recognized strings stay in Builder.
package struct MaskTargets: Sendable {
  package struct Hit: Equatable, Sendable {
    package let box: CGRect
    package let matches: [CGRect]
    package let sensitive: Bool
    package init(box: CGRect, matches: [CGRect] = [], sensitive: Bool = false) {
      self.box = box
      self.matches = matches
      self.sensitive = sensitive
    }
  }

  private struct Region: Sendable {
    let box: CGRect
    let group: Int
    let sensitive: Bool
  }
  private let regions: [Region]

  package func hit(at point: CGPoint) -> Hit? {
    let candidates = regions.lazy.filter { $0.box.contains(point) }
    guard
      let primary = candidates.min(by: {
        if $0.sensitive != $1.sensitive { return $0.sensitive }
        return $0.box.width * $0.box.height < $1.box.width * $1.box.height
      })
    else { return nil }
    let others = regions.lazy.filter {
      $0.group == primary.group && !$0.box.intersects(primary.box)
    }
    return Hit(box: primary.box, matches: others.map(\.box), sensitive: primary.sensitive)
  }

  package struct Builder {
    private let bounds: CGRect
    private var groups: [String: Int] = [:]
    private var regions: [Region] = []

    package init(size: CGSize) { bounds = CGRect(origin: .zero, size: size) }

    package mutating func addLine(
      _ text: String, groups sensitive: [Range<String.Index>],
      locate: (Range<String.Index>) -> CGRect?
    ) {
      var intervals = sensitive
      text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .byWords) {
        _, range, _, _ in
        guard !sensitive.contains(where: { $0.overlaps(range) }) else { return }
        intervals.append(range)
      }
      for range in intervals {
        guard let raw = locate(range), !raw.isEmpty, !raw.isInfinite else { continue }
        let padding = max(2, raw.height * 0.15)
        let box = raw.insetBy(dx: -padding, dy: -padding).intersection(bounds)
        guard !box.isEmpty else { continue }
        var key = text[range].precomposedStringWithCanonicalMapping.lowercased()
        if key.contains("@") { key.removeAll(where: \.isWhitespace) }
        guard !key.isEmpty else { continue }
        let group = groups[key] ?? groups.count
        groups[key] = group
        regions.append(Region(box: box, group: group, sensitive: sensitive.contains(range)))
      }
    }

    package func build() -> MaskTargets { MaskTargets(regions: regions) }
  }
}

package enum MaskGeometry {
  /// Undo floating-point drift from the view-to-image round trip at fractional zoom.
  /// Preserve intentional subpixel starts for outward coverage.
  package static func dragOrigin(_ point: CGPoint, scale: CGFloat) -> CGPoint {
    guard scale.isFinite, scale > 0 else { return point }
    func aligned(_ coordinate: CGFloat) -> CGFloat {
      let pixel = coordinate * scale
      let nearest = pixel.rounded()
      return abs(pixel - nearest) < 1e-9 ? nearest / scale : coordinate
    }
    return CGPoint(x: aligned(point.x), y: aligned(point.y))
  }

  /// Round outward on the source raster so antialiasing cannot expose edge pixels.
  package static func cover(_ box: CGRect, size: CGSize, scale: CGFloat) -> CGRect? {
    let clamped = box.standardized.intersection(CGRect(origin: .zero, size: size))
    guard scale.isFinite, scale > 0, !clamped.isEmpty, !clamped.isInfinite else { return nil }
    let pixels = clamped.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
    return pixels.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
      .intersection(CGRect(origin: .zero, size: size))
  }

  package static func translation(of boxes: [CGRect], by delta: CGPoint, size: CGSize) -> CGPoint {
    let extent = boxes.reduce(CGRect.null) { $0.union($1) }
    guard !extent.isEmpty else { return .zero }
    return CGPoint(
      x: min(max(delta.x, -extent.minX), size.width - extent.maxX),
      y: min(max(delta.y, -extent.minY), size.height - extent.maxY))
  }
}
