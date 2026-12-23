import Foundation
import NaturalLanguage

/// The native name tagging scheme is available in English. Locale-independent
/// rules in Privacy supplement it for Portuguese names and short OCR lines.
package final class SystemNameTagger: NameTagging {
  private let tagger = NLTagger(tagSchemes: [.nameType])
  package init() {}

  package func tagged(_ text: String, as tags: Set<NameType>, entire: Bool) -> Bool {
    let range = text.startIndex..<text.endIndex
    tagger.string = text
    tagger.setLanguage(.english, range: range)
    let nativeTags = Set(
      tags.map { kind -> NLTag in
        switch kind {
        case .personalName: return .personalName
        case .placeName: return .placeName
        case .organizationName: return .organizationName
        }
      })
    var found = false
    tagger.enumerateTags(
      in: range, unit: .word, scheme: .nameType,
      options: [.joinNames, .omitWhitespace, .omitPunctuation]
    ) { tag, span in
      guard let tag, nativeTags.contains(tag) else { return true }
      found = entire ? span == range : text[span].contains(where: \.isWhitespace)
      return !found
    }
    return found
  }
}
