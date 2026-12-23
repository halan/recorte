import CryptoKit
import Foundation
import RecortePII

package struct ReviewedRegion {
  package let category: String
  package let range: Range<String.Index>
  package let signature: RuleSignature?
}

/// A keyed digest and matching boundaries are enough to recognize a value in later OCR.
package struct RuleSignature: Codable, Hashable {
  package let digest: Data
  package let length: Int
  package let numeric: Bool
}

package enum RuleAction: String, Codable { case mask, ignore }

package struct PrivacyRule: Codable, Identifiable, Equatable {
  package var id: RuleSignature
  package var action: RuleAction
  package var label: String
  package var category: String
}

package struct PrivacyRules: Codable, Equatable {
  private var key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
  package private(set) var entries = [PrivacyRule]()
  package init() {}
  private static let words = try! NSRegularExpression(pattern: #"[\p{L}\p{M}\p{N}]+"#)
  private static let separators = Set(" +.()-/‐‑–")
  private static func tokens(_ text: String) -> [Range<String.Index>] {
    words.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
      Range($0.range, in: text)
    }
  }

  private func sign(_ value: String, length: Int, numeric: Bool) -> RuleSignature {
    let digest = HMAC<SHA256>.authenticationCode(
      for: Data(value.utf8), using: SymmetricKey(data: key))
    return RuleSignature(digest: Data(digest), length: length, numeric: numeric)
  }

  package func signature(for text: String) -> RuleSignature? {
    // Credentials are case- and punctuation-sensitive, including trailing symbols.
    if SensitiveTextDetector.containsCredential(text) {
      return sign("credential:" + text, length: Self.tokens(text).count, numeric: false)
    }
    let value = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    let words = Self.tokens(value)
    guard let first = words.first, let last = words.last else { return nil }
    if value.allSatisfy({ $0.isNumber || Self.separators.contains($0) }) {
      let digits = value.filter(\.isNumber)
      return sign(digits, length: digits.count, numeric: true)
    }
    let phrase = value[first.lowerBound..<last.upperBound].lowercased()
      .precomposedStringWithCanonicalMapping
    return sign(phrase, length: words.count, numeric: false)
  }

  package mutating func set(
    _ signature: RuleSignature, action: RuleAction, category: String, label: String = ""
  ) {
    let index = entries.firstIndex { $0.id == signature }
    let alias = label.trimmingCharacters(in: .whitespacesAndNewlines)
    let entry = PrivacyRule(id: signature, action: action, label: alias, category: category)
    if let index { entries[index] = entry } else { entries.append(entry) }
  }

  package mutating func remove(_ id: RuleSignature) { entries.removeAll { $0.id == id } }

  /// Ignore only an exact automatic detection. Always-mask rules may also find a
  /// previously missed phrase within a longer line. Never suppress a neighboring value.
  package func apply(to automatic: [TextRegion], in text: String) -> [ReviewedRegion] {
    let actions = Dictionary(
      entries.map { ($0.id, $0.action) }, uniquingKeysWith: { _, last in last })
    var hits = automatic.compactMap { region -> ReviewedRegion? in
      let id = signature(for: String(text[region.range]))
      if let id, actions[id] == .ignore { return nil }
      return ReviewedRegion(category: region.category, range: region.range, signature: id)
    }
    let always = Set(entries.filter { $0.action == .mask }.map(\.id))
    guard !always.isEmpty else { return hits }
    let counts = Set(always.filter { !$0.numeric }.map(\.length))
    let digits = Set(always.filter(\.numeric).map(\.length))
    let tokens = Self.tokens(text)
    func include(_ range: Range<String.Index>) {
      guard let id = signature(for: String(text[range])), always.contains(id),
        !hits.contains(where: {
          $0.range.lowerBound <= range.lowerBound && $0.range.upperBound >= range.upperBound
        })
      else { return }
      hits.append(ReviewedRegion(category: "Custom text", range: range, signature: id))
    }
    for start in tokens.indices {
      let lower = tokens[start].lowerBound
      for n in counts where n > 0 && n <= tokens.count - start {
        include(lower..<tokens[start + n - 1].upperBound)
      }
      guard let longest = digits.max() else { continue }
      var count = 0
      for end in start..<tokens.count {
        let word = tokens[end]
        guard text[word].allSatisfy(\.isNumber) else { break }
        if end > start
          && !text[tokens[end - 1].upperBound..<word.lowerBound].allSatisfy({
            $0.isWhitespace || Self.separators.contains($0)
          })
        {
          break
        }
        count += text[word].count
        if count > longest { break }
        if digits.contains(count) { include(lower..<word.upperBound) }
      }
    }
    return hits.sorted { $0.range.lowerBound < $1.range.lowerBound }
  }
}
