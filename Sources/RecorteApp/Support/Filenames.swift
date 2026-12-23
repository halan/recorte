import Foundation

func baseName() -> String {
  let fmt = DateFormatter()
  fmt.dateFormat = "yyyy-MM-dd HH.mm.ss"
  let prefix = UserDefaults.standard.string(forKey: "prefix") ?? "Recorte"
  return prefix.replacingOccurrences(of: "/", with: "-") + " " + fmt.string(from: Date())
}
