import CoreGraphics

package struct ScanResult {
  package let findings: [Finding]
  package let incomplete: Bool

  package init(findings: [Finding], incomplete: Bool) {
    self.findings = findings
    self.incomplete = incomplete
  }

  /// A rescan must keep manually drawn masks and one-off selection changes.
  package func merging(previous: [Finding], rules: PrivacyRules) -> [Finding] {
    let manual = previous.filter { $0.category == "Manual" }
    var remaining = previous.filter { $0.category != "Manual" }
    let forced = Set(rules.entries.filter { $0.action == .mask }.map(\.id))
    return findings.map { finding in
      // Vision may round a box differently on a second pass. Match one
      // occurrence at a time and keep its ID across undo and redo snapshots.
      guard
        let offset = remaining.firstIndex(where: { old in
          guard old.category == finding.category, old.signature == finding.signature else { return false }
          if old.rect == finding.rect { return true }
          return old.signature != nil && old.rect.insetBy(dx: -2, dy: -2).contains(finding.rect)
            && finding.rect.insetBy(dx: -2, dy: -2).contains(old.rect)
        })
      else { return finding }
      var updated = remaining.remove(at: offset)
      if finding.signature.map(forced.contains) == true { updated.selected = true }
      return updated
    } + manual
  }
}

package protocol PrivacyScanning: Sendable {
  func scan(_ source: CGImage, rules: PrivacyRules) -> ScanResult
}

package protocol PrivacyRuleRepository {
  func load() -> PrivacyRules?
  func save(_ rules: PrivacyRules) throws
}
