import Sharing
import SwiftUI

struct CollectionSettings: View {
  let library: HistoryModel
  @AppStorage("history") private var history = true
  @AppStorage("historyCapacity") private var capacity = 20
  @AppStorage("storeNothing") private var privateMode = false
  @AppStorage("omitMetadata") private var omit = false
  @AppStorage("omitText") private var omitText = false
  @AppStorage("omitApp") private var omitApp = false
  @AppStorage("saveBrowserAddress") private var address = false
  @AppStorage("omitMCPActivity") private var omitActivity = false

  private func control(_ key: Binding<Bool>, inverted: Bool = false) -> Binding<Bool> {
    Binding(
      get: { key.wrappedValue != inverted },
      set: { value in
        key.wrappedValue = value != inverted
        library.applyPolicy()
        if !MCPActivity().enabled { MCPActivity().clear() }
      })
  }
  var body: some View {
    Form {
      Section {
        Toggle(L("Store nothing"), isOn: control($privateMode))
        Text(
          L("Clears the collection and MCP activity. Saved files, previews and the clipboard are separate.")
        )
        .font(.caption).foregroundStyle(.secondary)
      }
      Section(L("Collection")) {
        Toggle(L("Keep history for this session"), isOn: control($history))
        Picker(L("History limit"), selection: $capacity) {
          ForEach([5, 10, 20, 50, 100], id: \.self) { i in Text(L("%ld images", i)).tag(i) }
        }.disabled(!history).onChange(of: capacity) { _, n in library.trim(n) }
        Text(L("History uses up to 100 MB of memory and clears when you quit."))
          .font(.caption).foregroundStyle(.secondary)
      }.disabled(privateMode)
      Section(L("Capture details")) {
        Toggle(L("Keep searchable metadata"), isOn: control($omit, inverted: true))
        Group {
          Toggle(L("Recognized text"), isOn: control($omitText, inverted: true))
          Toggle(L("App"), isOn: control($omitApp, inverted: true))
          Toggle(L("Full browser URL"), isOn: control($address))
          Text(L("URLs can contain private tokens. Turning a field off clears its existing values."))
            .font(.caption).foregroundStyle(.secondary)
        }.disabled(omit)
      }.disabled(privateMode || !history)
      Section("MCP") {
        Toggle(L("Keep the last five calls"), isOn: control($omitActivity, inverted: true))
      }.disabled(privateMode)
    }.formStyle(.grouped)
  }
}
