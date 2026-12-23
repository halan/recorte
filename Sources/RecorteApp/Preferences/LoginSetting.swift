import ServiceManagement
import SwiftUI

struct LoginSetting: View {
  @State private var status = SMAppService.mainApp.status
  @State private var error: String?

  var body: some View {
    Toggle(
      L("Open Recorte at login"),
      isOn: Binding(
        get: { status == .enabled },
        set: { enabled in
          error = nil
          do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
          } catch { self.error = error.localizedDescription }
          status = SMAppService.mainApp.status
        }
      )
    )
    .disabled(status == .requiresApproval)
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      status = SMAppService.mainApp.status
      if status == .enabled { error = nil }
    }
    if status == .requiresApproval || error != nil {
      Text(error ?? L("Allow Recorte in Login Items.")).font(.caption).foregroundStyle(.secondary)
      Button(L("Open Settings")) { SMAppService.openSystemSettingsLoginItems() }
    }
  }
}
