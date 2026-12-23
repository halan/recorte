#if DEBUG
  import AppKit
  import SwiftUI
  @testable import RecorteApp

  @MainActor func exerciseSuite(_ suite: String, _ controller: AppController) async {
    logQA("Suite " + suite)
    NSApp.activate(ignoringOtherApps: true)
    // The integrated harness has an owner window while transient panels open.
    // Keep an equivalent synthetic owner until the standalone check finishes.
    var owner: NSWindow?
    if ["permissions", "collection", "visual"].contains(suite) {
      let window = NSWindow(
        contentRect: CGRect(x: 32, y: 48, width: 220, height: 48),
        styleMask: [.titled], backing: .buffered, defer: false)
      window.title = "Recorte QA"
      controller.presentWindow(window)
      owner = window
      await expectEventually("Synthetic owner receives focus") { window.isKeyWindow }
    }
    defer { owner?.close() }
    switch suite {
    case "permissions":
      verifyPermissionPrompt()
      await verifyPermissionReport()
    case "recording":
      await verifyCameraPreview()
      verifyRecordingOverlay()
      let movie = try! await makeStudioFixture(markerSample())
      defer { try? FileManager.default.removeItem(at: movie) }
      await verifyRecordingDelivery(controller, movie: movie)
    case "collection":
      await verifyCollection()
      await verifyCaptureDetails()
    case "editor":
      await verifyScreenshotPlacement(controller)
      await verifyArrowEditing(controller)
      await verifyMarker(controller)
    case "video":
      let source = try! await makeStudioFixture(markerSample())
      controller.editVideo(try! await cameraProject(source))
      await expectEventually("The camera project opens") {
        controller.windows.openWindows.last?.contentView is NSHostingView<MovieEditor>
      }
      await documentCameraEditor(controller.windows.openWindows.last!)
      await verifyVideoInsertion(controller)
    case "privacy":
      await verifyInlinePrivacy(controller)
      await verifyEditorMasks(controller)
    case "selection":
      verifyVisualSelection()
      await verifyWindowSelection()
      await verifyMessageCapture(controller)
    case "visual":
      let prior = NSApp.appearance
      NSApp.appearance = NSAppearance(named: .darkAqua)
      verifySettings(controller)
      NSApp.appearance = prior
      await verifyEditorOpening(controller)
    default:
      checkUI(false, "Unknown desktop suite")
    }
    logQA("Finished")
    NSApp.terminate(nil)
  }
#endif
