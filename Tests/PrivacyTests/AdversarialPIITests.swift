import Foundation
import Privacy
import RecortePII
import Testing

// Compare original offsets as well as categories. Even one visible character is a failure.
private func probe(_ line: String, _ expected: [(String, String)]) {
  let hits = testDetector().regions(in: line)
  let actual = hits.map { "\($0.category) → \(line[$0.range])" }
  #expect(actual == expected.map { "\($0.0) → \($0.1)" }, "Input: \(line.debugDescription)")
}

@Test func invisibleInsertionsInsidePII() {
  for (category, value) in [
    ("Email", "qa+lab@example.org"), ("Full name", "Luísa da Silva"),
    ("Phone", "+1 (202) 555-0100"), ("CPF / CNPJ", "000.000.000-00"),
    ("CPF / CNPJ", "00.000.000/0000-00"), ("Card number", "4111 1111 1111 1111"),
    ("Secret", "CVV: 000"),
  ] {
    // Formatting controls, direction marks, embeddings, overrides and isolates.
    let controls =
      [0x00AD, 0x061C, 0x2060, 0xFEFF]
      + Array(0x200B...0x200F) + Array(0x202A...0x202E) + Array(0x2066...0x2069)
    for code in controls {
      let mark = Character(Unicode.Scalar(code)!)
      for index in value.indices.dropFirst() {
        var edited = value
        edited.insert(mark, at: index)
        probe("🧪\r\n📌 " + edited + " | ok", [(category, edited)])
      }
    }
  }
}

@Test func fullWidthOCRFields() {
  for (category, value) in [
    ("Email", "ｑａ＠ｅｘａｍｐｌｅ．ｏｒｇ"), ("Phone", "＋１ （２０２） ５５５－０１００"),
    ("Full name", "Ａｎａ Ｓｉｌｖａ"), ("CPF / CNPJ", "０００．０００．０００－００"),
    ("Secret", "Ｓｅｎｈａ： Demo!"), ("Card number", "４１１１－１１１１－１１１１－１１１１"),
  ] {
    probe("👩🏽‍💻 " + value, [(category, value)])
  }
}

@Test func adjacentNameAndMailbox() {
  for name in ["Ana Silva", "Léo dos Reis", "Zoë Quinn"] {
    for address in ["qa@example.org", "Ana.Silva@example.org", "test+lab@example.org"] {
      probe("Nome: \(name) \(address)", [("Full name", name), ("Email", address)])
    }
  }
}

@Test func benignLookalikes() {
  for line in [
    "2026-12-19 09:30", "Pedido: 00001234", "192.0.2.124", "Nome: Não informado",
    "Full name", "Save Changes", "example.org", "Ana\nSilva",
  ] {
    probe(line, [])
    probe(line.map(String.init).joined(separator: "\u{200B}"), [])
  }
}

@Test func mixedUnicodeContactRows() {
  for name in ["Lu\u{200B}ísa Silva", "Ｚoe\u{301} Quinn", "Ｎａｒａ dos Reis"] {
    for address in ["qa＠ex\u{2060}ample.org", "o'neil@example.org", "zoe\u{301}@example.org"] {
      let line = "📌 Nome： \(name) \(address) | CPF: ０００.０００.０００-００"
      probe(line, [("Full name", name), ("Email", address), ("CPF / CNPJ", "０００.０００.０００-００")])
    }
  }
}

// Ignore exactly the chosen original credential, even when the label needs normalization.
@Test func normalizedLabelsKeepDistinctRuleSignatures() throws {
  var rules = PrivacyRules()
  let detector = testDetector()
  for label in ["Ｓｅｎｈａ：", "To\u{200B}ken:"] {
    let first = label + " Sample!"
    let id = try #require(rules.signature(for: first))
    rules.set(id, action: .ignore, category: "Secret")
    #expect(rules.apply(to: detector.regions(in: first), in: first).isEmpty)
    for suffix in [" sample!", " Sample?"] {
      let other = label + suffix
      let kept = rules.apply(to: detector.regions(in: other), in: other)
      #expect(kept.map(\.category) == ["Secret"])
    }
  }
}

@Test func apostrophesInMailboxAndSurroundingQuotes() {
  for address in ["o'neil@example.org", "o’neil@example.org", "qa@example.org"] {
    for quote in ["", "'", "’"] {
      probe("Email: \(quote)\(address)\(quote)", [("Email", address)])
    }
  }
}
