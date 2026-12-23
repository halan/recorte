import Foundation

/// A suggestion in the original, unmodified input. The match stores no source text.
public struct TextRegion: Equatable, Sendable {
  public let category: String
  public let range: Range<String.Index>
}

/// Local Portuguese and English text detection. Use one instance per serial worker.
public final class SensitiveTextDetector {
  private struct RulesOnly: NameTagging {
    func tagged(_ text: String, as tags: Set<NameType>, entire: Bool) -> Bool { false }
  }

  /// Disable the system name model for deterministic, rule-only results.
  public convenience init(useSystemNames: Bool = true) {
    let tagger: any NameTagging = useSystemNames ? SystemNameTagger() : RulesOnly()
    self.init(names: PersonalNameDetector(tagger: tagger))
  }

  private let names: PersonalNameDetector
  package init(names: PersonalNameDetector) { self.names = names }
  package static func containsCredential(_ input: String) -> Bool {
    let text = DetectionLine(input).text
    return credentials.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
  }

  private static let credentials = try! NSRegularExpression(
    pattern: [
      #"\b(?:cv[cv]2?|security\h+code|secret\h+code|c[oó]digo\h+de\h+seguran[cç]a)(?:\h*[:=]\h*|\h+)\d{3,8}\b"#,
      #"\b(?:password|passphrase|senha|secret|api[ _-]?key|token)\s*[:=]\s*\S.*?(?=\h+[|•]\h+[\p{L} -]{2,30}[:=]|$)"#,
      #"\b(?:api[ _-]?key|password|senha|bearer|token|secret(?!\h+code\b))\s*[:= ]\s*\S+"#,
      #"\b(?:sk-|ghp_|AKIA)[\w-]{8,}"#,
    ].joined(separator: "|"), options: .caseInsensitive)
  // A loose phone pattern can otherwise consume a date and the hour before the colon.
  private static let timestamp = try! NSRegularExpression(
    pattern:
      #"(?<!\d)(?:\d{4}[./-]\d{1,2}[./-]\d{1,2}|\d{1,2}[./-]\d{1,2}[./-](?:\d{4}|\d{2}))[T,\h]+(?:(?:às|at)\h+)?(?:[01]?\d|2[0-3])[:h.][0-5]\d(?::[0-5]\d)?(?:\h*[ap]m)?(?!\d)"#,
    options: .caseInsensitive)

  private static func numberRanges(
    in line: String, whole: NSRange, excluding hits: [TextRegion]
  ) -> [NSRange] {
    // A loose number spanning a recognized ID and a phone would be discarded
    // as overlapping, leaving the phone uncovered. Search only the gaps.
    let blocked =
      timestamp.matches(in: line, range: whole).map(\.range)
      + hits.map { NSRange($0.range, in: line) }
    var start = 0
    var ranges = [NSRange]()
    for span in blocked.sorted(by: { $0.location < $1.location }) {
      if span.location > start {
        ranges.append(NSRange(location: start, length: span.location - start))
      }
      start = max(start, NSMaxRange(span))
    }
    if start < whole.length {
      ranges.append(NSRange(location: start, length: whole.length - start))
    }
    return ranges
  }

  private static let numbers = try! NSRegularExpression(
    pattern: [
      // Brazilian and North American phone groups can appear right next to other numbers.
      #"(?:(?:\+55\h*|55\h+)?(?:\(\d{2}\)|\d{2}[.\h-])[.\h-]*(?:9[.\h-]?)?\d{4}[.\h-]?\d{4})"#,
      #"(?:(?:\+?1[.\h-]?)?(?:\(\d{3}\)|\d{3})[.\h-]*\d{3}[.\h-]?\d{4})"#,
      // A final group can extend a card to 19 digits. Leave dates and neighboring phones alone.
      #"(?:\d{4}[\h‐‑–-]){3}\d{4}(?:[\h‐‑–-]\d{1,3}(?![\h./‐‑–-]\d))?"#,
      #"\d{4}[\h‐‑–-]\d{6}[\h‐‑–-]\d{5}"#,
      #"\+?\d{7,19}"#,
      #"(?:\+\h*|\()?\d(?:[\h./‐‑–-]?\(?\d|\)\h?\d){6,18}"#,
    ].map { "(?<!\\d)(?:" + $0 + ")(?!\\d)" }.joined(separator: "|"))

  // Share the mailbox boundary with name detection so an adjacent address cannot
  // absorb a labeled name. An apostrophe can occur inside a mailbox or quote it.
  static let mailbox = #"[\p{L}\p{N}._%+-][\p{L}\p{M}\p{N}._%+'’-]*\h*@"#

  private static let patterns: [(String, NSRegularExpression)] = [
    ("Secret", credentials),
    (
      "Email",
      try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{M}\p{N}._%+-])\#(mailbox)\h*[\p{L}\p{M}\p{N}.-]+\.[\p{L}]{2,}"#)
    ),
    (
      "CPF / CNPJ",
      try! NSRegularExpression(
        pattern: #"\b(?:\d{3}\.\d{3}\.\d{3}-?\d{2}|\d{2}\.?\d{3}\.?\d{3}/\d{4}-?\d{2})\b"#)
    ),
    (
      "Card number",
      // A partially masked number may still show its first four, six or eight digits.
      try! NSRegularExpression(
        pattern:
          #"(?:(?<![\p{L}\d.-])(?<!\d\h)\d{4}(?:[\h-]?\d{2,4})?[\h-]?)?[•●*xX]{2}(?:[\h-]?[•●*xX]){2,13}[\h-]?\d{4}\b"#
      )
    ),
    ("Number", numbers),
  ]

  private func numberCategory(_ text: Substring, prefix: Substring) -> String? {
    let digits = text.filter(\.isNumber)
    let label = prefix.suffix(18).lowercased().split(whereSeparator: { !$0.isLetter }).last
    if let label, ["pedido", "order", "protocolo", "ticket"].contains(String(label)),
      digits.count < 13
    {
      return nil
    }
    if label == "cpf" || label == "cnpj" { return "CPF / CNPJ" }
    if text.range(
      of:
        #"^(?:\d{4}[./-]\d{1,2}[./-]\d{1,2}|\d{1,2}[./-]\d{1,2}[./-]\d{2,4}|\d{1,3}(?:\.\d{1,3}){3})$"#,
      options: .regularExpression) != nil
    {
      return nil
    }
    if text.contains("+") || text.contains("(") { return "Phone" }
    if (13...19).contains(digits.count) {
      if digits.count == 13 && digits.hasPrefix("55") && digits.dropFirst(4).first == "9" {
        return "Phone"
      }
      return "Card number"
    }
    return "Phone"
  }

  /// Returns non-overlapping matches in reading order. Names and secrets never span lines.
  public func regions(in text: String) -> [TextRegion] {
    guard text.contains(where: \.isNewline) else { return lineRegions(in: text) }
    return text.split(whereSeparator: \.isNewline).flatMap { line in
      let value = String(line)
      // A String copied from a slice has its own indices. Rebase both ends on the input.
      func original(_ index: String.Index) -> String.Index {
        line.utf8.index(line.startIndex, offsetBy: value.utf8.distance(from: value.startIndex, to: index))
      }
      return lineRegions(in: value).map { hit in
        TextRegion(
          category: hit.category,
          range: original(hit.range.lowerBound)..<original(hit.range.upperBound))
      }
    }
  }

  private func lineRegions(in input: String) -> [TextRegion] {
    let line = DetectionLine(input)
    let text = line.text
    let whole = NSRange(text.startIndex..., in: text)
    var hits = [TextRegion]()
    for (category, pattern) in Self.patterns {
      let spans = category == "Number" ? Self.numberRanges(in: text, whole: whole, excluding: hits) : [whole]
      for match in spans.flatMap({ pattern.matches(in: text, range: $0) }) {
        guard let range = Range(match.range, in: text),
          !hits.contains(where: { $0.range.overlaps(range) })
        else { continue }
        let kind =
          category == "Number"
          ? numberCategory(text[range], prefix: text[..<range.lowerBound]) : category
        if let kind { hits.append(TextRegion(category: kind, range: range)) }
      }
    }
    for range in names.ranges(in: text) where !hits.contains(where: { $0.range.overlaps(range) }) {
      hits.append(TextRegion(category: "Full name", range: range))
    }
    return hits.sorted { $0.range.lowerBound < $1.range.lowerBound }.map(line.original)
  }
}
