import CoreGraphics
import Foundation

package struct Finding: Identifiable, Equatable {
  package let id = UUID()
  package let category: String
  package let rect: CGRect
  package var selected = true
  package var signature: RuleSignature?

  package init(category: String, rect: CGRect, signature: RuleSignature? = nil) {
    self.category = category
    self.rect = rect
    self.signature = signature
  }
}

package enum MaskStyle: String, CaseIterable {
  package static let initial = Self.pixelate
  case cover = "Blackout"
  case blur = "Blur"
  case pixelate = "Pixelate"
}
