import AppKit

@MainActor
package func runRecorte() {
  let controller = AppController()
  runApplication(with: controller)
}

/// Keep the coordinator alive while AppKit holds a weak reference to its delegate.
@MainActor
func runApplication(with controller: AppController) {
  let application = NSApplication.shared
  application.delegate = controller
  defer { application.delegate = nil }
  withExtendedLifetime(controller) { application.run() }
}
