import Foundation

/// Match on a temporary view, then map back to the exact OCR string used by Vision.
/// Keep both edges per UTF-16 unit so ignored marks between matches belong to neither.
struct DetectionLine {
  let text: String
  private let source: [Range<String.Index>]

  private static func mappedScalar(_ scalar: Unicode.Scalar) -> Unicode.Scalar? {
    switch scalar.value {
    case 0x00AD, 0x061C, 0x200B...0x200F, 0x202A...0x202E, 0x2060, 0x2066...0x2069, 0xFEFF:
      nil
    case 0xFF01...0xFF5E: Unicode.Scalar(scalar.value - 0xFEE0)
    default: scalar
    }
  }

  init(_ input: String) {
    guard input.unicodeScalars.contains(where: { Self.mappedScalar($0) != $0 }) else {
      text = input
      source = []
      return
    }
    var mapped = ""
    var bounds = [Range<String.Index>]()
    for start in input.indices {
      let span = start..<input.index(after: start)
      for scalar in input[start].unicodeScalars {
        guard let output = Self.mappedScalar(scalar) else { continue }
        mapped.unicodeScalars.append(output)
        for _ in output.utf16 { bounds.append(span) }
      }
    }
    text = mapped
    source = bounds
  }

  func original(_ hit: TextRegion) -> TextRegion {
    guard !source.isEmpty else { return hit }
    let range = NSRange(hit.range, in: text)
    let start = source[range.location].lowerBound
    let end = source[NSMaxRange(range) - 1].upperBound
    return TextRegion(category: hit.category, range: start..<end)
  }
}
