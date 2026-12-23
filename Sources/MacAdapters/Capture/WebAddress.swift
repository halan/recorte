import Foundation

package func webAddress(_ value: String?) -> String? {
  guard let value, value.utf8.count <= 8192, !value.contains(where: { $0.isWhitespace }),
    let fields = URLComponents(string: value),
    ["https", "http"].contains(fields.scheme?.lowercased()),
    fields.host?.isEmpty == false, fields.user == nil, fields.password == nil
  else { return nil }
  return value
}
