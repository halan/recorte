import Privacy
import SwiftUI

@MainActor final class PrivacyRuleBook: ObservableObject {
  private let repository: (any PrivacyRuleRepository)?
  @Published private(set) var rules: PrivacyRules

  init(repository: (any PrivacyRuleRepository)? = nil) {
    self.repository = repository
    rules = repository?.load() ?? PrivacyRules()
  }

  func update(_ change: (inout PrivacyRules) -> Void) {
    var next = rules
    change(&next)
    guard next != rules else { return }
    do {
      try repository?.save(next)
      rules = next
    } catch { NSApp.presentError(error) }
  }
}
