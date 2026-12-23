import Foundation

package struct RulerFormat {
  package enum Unit: String, CaseIterable { case both, pixels, points, rounded }
  package enum Copy: String, CaseIterable {
    case label, dimensions, widthFirst, heightFirst, css, cssHeight, sass, sassHeight
  }
  package var unit: Unit
  package var copy: Copy
  package var ratio: Bool
  package var locale: Locale
  package init(
    unit: Unit = .both, copy: Copy = .label, ratio: Bool = false, locale: Locale = .current
  ) {
    self.unit = unit
    self.copy = copy
    self.ratio = ratio
    self.locale = locale
  }

  private func number(_ n: CGFloat, code: Bool = false) -> String {
    Double(n).formatted(
      .number.locale(code ? Locale(identifier: "en_US_POSIX") : locale).precision(
        .fractionLength(0...3)
      ).grouping(.never))
  }

  package func label(_ size: CGSize, scale: CGFloat) -> String {
    let axes = [size.width, size.height].filter { $0 > 0 }
    guard !axes.isEmpty, scale > 0 else { return "" }
    let pixels = axes.map { Int(($0 * scale).rounded()) }
    let px = pixels.map(String.init).joined(separator: " × ") + " px"
    let pt =
      axes.map { number(unit == .rounded ? $0.rounded() : $0) }.joined(separator: " × ") + " pt"
    var text: String
    switch unit {
    case .both: text = scale > 1 ? px + (axes.count == 1 ? "  ·  " : " · ") + pt : px
    case .pixels: text = px
    case .points, .rounded: text = pt
    }
    if ratio, pixels.count == 2, pixels.min()! > 0 {
      var a = pixels[0]
      var b = pixels[1]
      while b > 0 { (a, b) = (b, a % b) }
      text += " · \(pixels[0]/a):\(pixels[1]/a)"
    }
    return text
  }

  /// Code uses logical dimensions unless physical pixels are explicitly selected.
  package func clipboard(_ size: CGSize, scale: CGFloat) -> String {
    if copy == .label { return label(size, scale: scale) }
    var fields: [(String, String)] = []
    for (axis, value) in [("width", size.width), ("height", size.height)] where value > 0 {
      let n =
        unit == .pixels ? (value * scale).rounded() : (unit == .rounded ? value.rounded() : value)
      fields.append((axis, number(n, code: true)))
    }
    if [.heightFirst, .cssHeight, .sassHeight].contains(copy) { fields.reverse() }
    switch copy {
    case .css, .cssHeight, .sass, .sassHeight:
      let suffix = copy == .css || copy == .cssHeight ? ";" : ""
      return fields.map { "\($0.0): \($0.1)px\(suffix)" }.joined(separator: "\n")
    default: return fields.map { $0.1 }.joined(separator: copy == .dimensions ? " × " : ", ")
    }
  }
}
