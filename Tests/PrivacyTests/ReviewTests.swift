import Foundation
import Privacy
import Testing

@Test func rescansKeepManualMasksAndHonorForcedMatches() throws {
  #expect(MaskStyle.initial == .pixelate)
  var rules = PrivacyRules()
  let signature = try #require(rules.signature(for: "demo@example.org"))
  let region = CGRect(x: 40, y: 50, width: 100, height: 20)
  let manual = Finding(category: "Manual", rect: CGRect(x: 2, y: 3, width: 24, height: 20))
  let found = Finding(category: "Email", rect: region, signature: signature)
  var deselected = found
  deselected.selected = false
  let scan = ScanResult(findings: [found], incomplete: false)
  let previous = [manual, deselected]
  #expect(scan.merging(previous: previous, rules: rules) == [deselected, manual])
  rules.set(signature, action: .mask, category: "Email")
  #expect(scan.merging(previous: previous, rules: rules) == [found, manual])
}

@Test func repeatedScansPreserveDistinctOccurrencesAcrossSmallOCRRoundingChanges() throws {
  let rules = PrivacyRules()
  let signature = try #require(rules.signature(for: "demo@example.org"))
  let box = CGRect(x: 5, y: 10, width: 120, height: 22)
  var first = Finding(category: "Email", rect: box, signature: signature)
  first.selected = false
  let second = Finding(category: "Email", rect: box.offsetBy(dx: 0, dy: 60), signature: signature)
  let fresh = [second, first].map {
    Finding(category: "Email", rect: $0.rect.offsetBy(dx: 1, dy: -1), signature: signature)
  }
  let result = ScanResult(findings: fresh, incomplete: false)
  #expect(result.merging(previous: [first, second], rules: rules) == [second, first])
}
