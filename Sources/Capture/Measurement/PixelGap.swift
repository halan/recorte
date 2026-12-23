import CoreGraphics

/// Half-open interval of empty pixels, bounded by the edges of two different elements.
/// Distances are measured between pixel boundaries, never between pixel centers.
package struct PixelGap: Equatable, Sendable {
  package let lower: Int
  package let upper: Int

  package init?(_ lower: Int, _ upper: Int) {
    guard lower >= 0, upper > lower else { return nil }
    self.lower = lower
    self.upper = upper
  }

  package var length: Int { upper - lower }
  package var middle: Int { lower + length / 2 }

  /// On an odd gap the spare pixel stays on the outside of the selection.
  package func cut(keeping margin: Int, nextToLower: Bool) -> Int? {
    guard margin >= 0, margin <= length else { return nil }
    return nextToLower ? lower + margin : upper - margin
  }

  package func contains(_ value: Int) -> Bool { lower < value && value < upper }
}

/// The cursor and rectangles are in display points. Gaps always use physical pixels.
package struct GapMeasurement: Equatable {
  package let horizontal: PixelGap?
  package let vertical: PixelGap?
}

package struct AxisSelection: Equatable {
  package let first: Int
  package let last: Int
  package let margin: Int?
  package let mirrored: Bool
  package let insufficientSpace: Int?
  let firstEdge: Int?
  let lastEdge: Int?

  init(
    first: Int, last: Int, firstEdge: Int? = nil, lastEdge: Int? = nil, margin: Int? = nil,
    mirrored: Bool = false, insufficientSpace: Int? = nil
  ) {
    self.first = first
    self.last = last
    self.firstEdge = firstEdge
    self.lastEdge = lastEdge
    self.margin = margin
    self.mirrored = mirrored
    self.insufficientSpace = insufficientSpace
  }
}

package struct SelectionPreview: Equatable {
  package let raw: CGRect
  package let box: CGRect
  package let x: AxisSelection
  package let y: AxisSelection
  package var group: GroupGuide?
  package var changed: Bool { box != raw || x.mirrored || y.mirrored }
}

/// The content frame excludes padding. The suggested inset is in physical pixels.
package struct GroupGuide: Equatable {
  package let content: CGRect
  package let suggestedMargin: Int?
  package let equalized: Bool
}
