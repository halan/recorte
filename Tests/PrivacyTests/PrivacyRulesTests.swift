import Foundation
import Privacy
import Testing

@Test func falsePositiveOnlyIgnoresMatchingValue() throws {
  var rules = PrivacyRules()
  let line = "(202) 555-0123 and (202) 555-0124"
  let automatic = testDetector().regions(in: line)
  let id = try #require(rules.signature(for: "2025550123"))
  rules.set(id, action: .ignore, category: "Phone", label: "Sample")
  let kept = rules.apply(to: automatic, in: line)
  #expect(kept.map { String(line[$0.range]) } == ["(202) 555-0124"])
  rules.set(id, action: .mask, category: "Phone")
  #expect(rules.entries.count == 1)
  #expect(rules.apply(to: automatic, in: line).count == 2)
  rules.remove(id)
  #expect(rules.entries.isEmpty)
  #expect(rules.apply(to: automatic, in: line).count == 2)
}

@Test func additionalRulesFindMissedTextAndFormattedNumbers() throws {
  var rules = PrivacyRules()
  for value in ["Example team", "4111111111111111", "Project-72", "Nina"] {
    let id = try #require(rules.signature(for: value))
    rules.set(id, action: .mask, category: "Custom text")
  }
  let line = "  EXAMPLE   Team • 4111-1111-1111-1111 • Project-72 • Nina, Ninah, Nina"
  let hits = rules.apply(to: [], in: line)
  #expect(
    hits.map { String(line[$0.range]) } == [
      "EXAMPLE   Team", "4111-1111-1111-1111",
      "Project-72", "Nina", "Nina",
    ])
  #expect(rules.apply(to: [], in: "Project 72, 41111111111111112").isEmpty)
  #expect(rules.signature(for: "  ") == nil)
}

@Test func rulesPersistWithoutSourceValues() throws {
  var rules = PrivacyRules()
  let value = "private-test@example.org"
  let id = try #require(rules.signature(for: value))
  rules.set(id, action: .ignore, category: "Email", label: "Test inbox")
  let data = try JSONEncoder().encode(rules)
  #expect(!String(decoding: data, as: UTF8.self).contains(value))
  let loaded = try JSONDecoder().decode(PrivacyRules.self, from: data)
  #expect(loaded.signature(for: value.uppercased()) == id)
  #expect(PrivacyRules().signature(for: value) != id)
  #expect(loaded.apply(to: testDetector().regions(in: value), in: value).isEmpty)
}

@Test func caseAndPunctuationInCredentials() throws {
  var rules = PrivacyRules()
  let detector = testDetector()
  for (first, other) in [("Senha: example!", "Senha: example?"), ("Token: AbC", "Token: abc")] {
    let id = try #require(rules.signature(for: first))
    rules.set(id, action: .ignore, category: "Secret")
    #expect(rules.apply(to: detector.regions(in: first), in: first).isEmpty)
    #expect(rules.apply(to: detector.regions(in: other), in: other).count == 1)
  }
  let row = "Secret: sample value | Email: demo@example.org"
  #expect(
    detector.regions(in: row).map { String(row[$0.range]) } == [
      "Secret: sample value", "demo@example.org",
    ])
  let phrase = "Password: sample phrase!"
  #expect(detector.regions(in: phrase).first?.range == phrase.startIndex..<phrase.endIndex)
}
