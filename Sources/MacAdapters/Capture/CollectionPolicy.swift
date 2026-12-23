import Foundation

/// Retention choices apply before indexing capture metadata.
package struct CollectionPolicy: Sendable {
  package let enabled, text, application, address: Bool

  package init(_ defaults: UserDefaults = .standard) {
    enabled =
      (defaults.object(forKey: "history") as? Bool ?? true)
      && !defaults.bool(forKey: "storeNothing")
    let metadata = enabled && !defaults.bool(forKey: "omitMetadata")
    text = metadata && !defaults.bool(forKey: "omitText")
    application = metadata && !defaults.bool(forKey: "omitApp")
    address = metadata && defaults.bool(forKey: "saveBrowserAddress")
  }
}
