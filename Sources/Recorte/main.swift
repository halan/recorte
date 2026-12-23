import AppKit
import Foundation
import MacAdapters
import RecorteApp
import Sharing

ScreenAccessProbe.handleCommandLine()

if CommandLine.arguments.contains("--mcp") {
  let store = FileCaptureStore()
  store.clean()
  let version =
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
  let activity = MCPActivity()
  let server = CaptureServer(
    store: store, version: version,
    recognize: { data in
      guard let image = NSBitmapImageRep(data: data)?.cgImage else { return nil }
      return try? recognizeText(image, barcodes: false)
    }, audit: activity.record)
  while let line = readLine() {
    if var response = server.response(to: Data(line.utf8)) {
      response.append(10)
      FileHandle.standardOutput.write(response)
    }
  }
} else if CommandLine.arguments.contains("--test") {
  runBundleChecks()
} else {
  runRecorte()
}
