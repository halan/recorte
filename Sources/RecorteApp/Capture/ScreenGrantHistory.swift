import Foundation
import Security

/// A hint for a denied screen check, never a source of authorization.
/// The OS does not expose the contents of its permission list here.
enum ScreenGrantHistory {
  enum Hint { case normal, changed, unknownLocalBuild }
  static let key = "lastAuthorizedScreenRequirement"

  private static let identity: (requirement: Data, local: Bool)? = {
    var code: SecCode?
    var requirement: SecRequirement?
    var data: CFData?
    var info: CFDictionary?
    var file: SecStaticCode?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
      SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
      SecCodeCopyDesignatedRequirement(file, [], &requirement) == errSecSuccess, let requirement,
      SecCodeCheckValidity(code, [], requirement) == errSecSuccess,
      SecRequirementCopyData(requirement, [], &data) == errSecSuccess, let data,
      SecCodeCopySigningInformation(file, [], &info) == errSecSuccess,
      let flags = (info as? [String: Any])?[kSecCodeInfoFlags as String] as? UInt32
    else { return nil }
    return (data as Data, flags & SecCodeSignatureFlags.adhoc.rawValue != 0)
  }()

  static func rememberGrant() {
    guard let identity, UserDefaults.standard.data(forKey: key) != identity.requirement else { return }
    UserDefaults.standard.set(identity.requirement, forKey: key)
  }

  static func hint(previous: Data?, local: Bool, matches: (Data) -> Bool?) -> Hint {
    guard let previous else { return local ? .unknownLocalBuild : .normal }
    return matches(previous) == false ? .changed : .normal
  }

  static func deniedHint() -> Hint {
    guard let identity else { return .normal }
    return hint(previous: UserDefaults.standard.data(forKey: key), local: identity.local) { data in
      if data == identity.requirement { return true }
      var code: SecCode?
      var requirement: SecRequirement?
      guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
        SecRequirementCreateWithData(data as CFData, [], &requirement) == errSecSuccess,
        let requirement
      else { return nil }
      switch SecCodeCheckValidity(code, [], requirement) {
      case errSecSuccess: return true
      case errSecCSReqFailed: return false
      default: return nil
      }
    }
  }
}
