import Foundation
import Privacy

/// Keep the existing key and serialized form so upgrades preserve local exceptions.
package struct PreferencesRuleRepository: PrivacyRuleRepository {
  private let defaults: UserDefaults
  private let key = "privacyRules.v1"

  package init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  package func load() -> PrivacyRules? {
    guard let data = defaults.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(PrivacyRules.self, from: data)
  }

  package func save(_ rules: PrivacyRules) throws {
    defaults.set(try JSONEncoder().encode(rules), forKey: key)
  }
}
