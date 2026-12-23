import MacAdapters
import SwiftUI

struct Scanned: View {
  @State var value: String
  @State var copied = false
  @State var singleLine = false
  var body: some View {
    VStack {
      TextEditor(text: $value).font(.body).frame(width: 480, height: 260).guide(.review)
      HStack {
        Toggle(L("Remove line breaks"), isOn: $singleLine).guide(.lines)
        Text(value.count == 1 ? L("1 character") : L("%ld characters", value.count))
          .foregroundStyle(.secondary)
        Spacer()
        Button(copied ? L("Copied") : L("Copy text")) {
          NSPasteboard.general.clearContents()
          copied = NSPasteboard.general.setString(
            singleLine ? value.components(separatedBy: .newlines).joined(separator: " ") : value,
            forType: .string)
        }.buttonStyle(.borderedProminent)
      }
    }.padding()
  }
}
extension AppController {
  func recognize(_ image: NSImage) {
    guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let s = try recognizeText(cg)
        DispatchQueue.main.async {
          if s.isEmpty {
            info(L("No text or codes found."))
          } else {
            self.presentWindow(host(Scanned(value: s), L("Text and codes · Review before copying")))
          }
        }
      } catch { DispatchQueue.main.async { NSApp.presentError(error) } }
    }
  }
}
