import Foundation

package enum NameType { case personalName, placeName, organizationName }

package protocol NameTagging {
  func tagged(_ text: String, as tags: Set<NameType>, entire: Bool) -> Bool
}

/// One detector per OCR request. Keep source ranges so Vision can locate the entire name,
/// even when the tagger only recognizes part of a compound name.
package final class PersonalNameDetector {
  private let tagger: any NameTagging
  package init(tagger: any NameTagging) { self.tagger = tagger }

  private static let word =
    #"(?:\p{Lu}\.|[dD]['’]\p{Lu}[\p{L}\p{M}]+|\p{Lu}[\p{L}\p{M}]*(?:['’‐‑-][\p{L}\p{M}]+)*)"#
  private static let particle = #"(?i:da|das|de|do|dos|del|di|du|e|la|van|von|der|den)"#
  // OCR often joins a contact row into one line. Stop before the next field
  // or a message verb, even for case-insensitive name fields.
  private static let boundary =
    #"(?!\#(SensitiveTextDetector.mailbox)|(?i:(?:cpf|cnpj|e-?mail|tel|telefone|phone|celular|nome|name|cliente|client|address|endereço|status)\h*[:=]|enviou\b|sent\b|updated\b|compartilhou\b|shared\b))"#
  private static let sequence = #"\#(word)(?:\h+\#(boundary)(?:\#(particle)\h+){0,2}\#(word)){0,7}"#
  private static let candidates = try! NSRegularExpression(
    pattern: #"(?<![\p{L}\p{N}.@_/])\#(sequence)(?![\p{L}\p{N}@_/])"#)
  private static let leadingContext = try! NSRegularExpression(
    pattern:
      #"(?i)^(?:(?:invited|inviting|welcome|dear|hello|hi|from|to|by|author|client|customer|mr|mrs|ms|dr|olá|prezad[oa]|convidou|autor|cliente|usuário|sr|sra|dra)\.?\h+){1,2}"#
  )
  private static let payer = try! NSRegularExpression(
    pattern: #"\b(?i:pago\h+por|paid\h+by)\h*[:–—-]?\h+(\#(sequence))"#)
  private static let fields = try! NSRegularExpression(
    pattern:
      #"\b(?:nome(?: completo)?|(?:full )?name|cliente|client|customer|paciente|patient|autor|author)\s*[:=–—-]\s*(\#(sequence))"#,
    options: .caseInsensitive)
  private static let particles = Set(
    "da das de do dos del di du e la van von der den".split(separator: " ").map(String.init))
  // Short OCR lines have little linguistic context. Common family names help with
  // uncommon given names and with systems that lack a local name tagging model.
  private static let surnames = Set(
    """
    almeida alves araujo barros batista bezerra campos cardoso carvalho costa dias fernandes ferreira
    gomes lima lopes martins mendes monteiro moraes moreira nascimento oliveira pereira pinheiro pinto
    ramos ribeiro rocha rodrigues santos silva souza sousa teixeira vieira
    brown carter davis doe garcia harris johnson jones lee miller oneill smith taylor thomas
    watson white williams wilson
    """.split(whereSeparator: \.isWhitespace).map(String.init))
  private static let missingValues: Set<String> = [
    "nao informado", "nao disponivel", "sem registro", "not available", "not provided",
  ]
  private static let nonNames = Set(
    """
    account app area banco cadastro cartao codigo configuracoes conta contact dados data download
    endereco file full imagem login menu name nome open pagamento perfil privacy projeto
    report rua salvar screen settings sobrenome studio support trabalho usuario video workspace
    """.split(whereSeparator: \.isWhitespace).map(String.init))

  package func ranges(in line: String) -> [Range<String.Index>] {
    let entire = NSRange(line.startIndex..., in: line)
    var result = [Range<String.Index>]()
    for (regex, group) in [(Self.fields, 1), (Self.payer, 1), (Self.candidates, 0)] {
      for match in regex.matches(in: line, range: entire) {
        guard var range = Range(match.range(at: group), in: line),
          !result.contains(where: { $0.overlaps(range) })
        else { continue }
        if let prefix = Self.leadingContext.firstMatch(in: line, range: NSRange(range, in: line)),
          let skip = Range(prefix.range, in: line)
        {
          range = skip.upperBound..<range.upperBound
        }
        // A currency column can be joined to the payer by OCR.
        if line[range.upperBound...].hasPrefix("$"), line[range].hasSuffix(" R") {
          range = range.lowerBound..<line.index(range.upperBound, offsetBy: -2)
        }
        let value = String(line[range])
        if let join = line.range(of: " e ", options: .caseInsensitive, range: range) {
          let left = range.lowerBound..<join.lowerBound
          let right = join.upperBound..<range.upperBound
          let sharedSurname =
            line[left].first?.isUppercase == true
            && line[left].allSatisfy(\.isLetter) && line[left].count > 1
            && !Self.nonNames.contains(line[left].lowercased())
          if (sharedSurname || isFullName(String(line[left]), labeled: false))
            && isFullName(String(line[right]), labeled: false)
          {
            result.append(contentsOf: [left, right])
            continue
          }
        }
        if isFullName(value, labeled: group == 1) { result.append(range) }
      }
    }
    return result.sorted { $0.lowerBound < $1.lowerBound }
  }

  private func isFullName(_ value: String, labeled: Bool) -> Bool {
    let parts = value.split { $0.isWhitespace || $0.isNumber || "-‐‑".contains($0) }
    guard parts.count >= 2 else { return false }
    let words = parts.map {
      String($0).folding(
        options: [.diacriticInsensitive, .caseInsensitive],
        locale: Locale(identifier: "en_US_POSIX")
      ).filter(\.isLetter)
    }
    let content = words.filter { !Self.particles.contains($0) }
    guard content.count >= 2, let last = content.last, last.count > 1,
      !words.contains(where: Self.nonNames.contains)
    else { return false }
    if Self.missingValues.contains(words.joined(separator: " ")) { return false }
    if labeled { return true }
    if ["sao", "santa", "santo"].contains(words.first ?? "") { return false }
    if Self.surnames.contains(last) { return true }
    // Check the original spelling before stripping apostrophes for the name tagger.
    if parts.last?.range(of: #"^[oOdD]['’]\p{Lu}[\p{L}\p{M}]+$"#, options: .regularExpression)
      != nil
    {
      return true
    }

    // A long name may be tagged as a single place even when both pairs are
    // recognized independently as people's names.
    if content.count >= 4,
      tagger.tagged(
        content.prefix(2).joined(separator: " ").capitalized, as: [.personalName], entire: true),
      tagger.tagged(
        content.suffix(2).joined(separator: " ").capitalized, as: [.personalName], entire: true)
    {
      return true
    }
    // Respect place and organization spans before removing surname particles.
    if tagger.tagged(value, as: [.placeName, .organizationName], entire: true) { return false }
    return tagger.tagged(
      content.joined(separator: " ").capitalized, as: [.personalName], entire: false)
  }

}
