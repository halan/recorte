import Foundation

// Reserve each name when writing, including simultaneous captures from several displays.
package func saveUniquePNG(_ data: Data, folder: URL, name: String) throws -> URL {
  try saveUniqueImage(data, folder: folder, name: name, fileExtension: "png")
}

func saveUniqueImage(_ data: Data, folder: URL, name: String, fileExtension: String) throws -> URL {
  let stem = String(name.replacingOccurrences(of: "/", with: "-").prefix(90))
  for index in 1...1000 {
    let suffix = index == 1 ? "" : " (\(index))"
    let url = folder.appendingPathComponent(stem + suffix + "." + fileExtension)
    do {
      try data.write(to: url, options: .withoutOverwriting)
      return url
    } catch CocoaError.fileWriteFileExists { continue }
  }
  throw CocoaError(.fileWriteFileExists)
}
