import AVFoundation
import SwiftUI
import VideoStudio

extension AppController {
  @discardableResult
  func recordingPreview(
    _ url: URL, from source: CGRect?, clicks: [MovieClick], pointer: PointerTrack? = nil,
    project: URL? = nil
  ) async -> OverlayPanel? {
    let gif = url.pathExtension.lowercased() == "gif"
    let poster: NSImage
    if gif, let image = NSImage(contentsOf: url) {
      poster = image
    } else {
      let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
      generator.appliesPreferredTrackTransform = true
      generator.maximumSize = CGSize(width: 2048, height: 2048)
      if let frame = try? await generator.image(at: .zero).image {
        poster = NSImage(cgImage: frame, size: .zero)
      } else {
        poster = NSWorkspace.shared.icon(forFile: url.path)
      }
    }
    guard let cg = poster.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let panel = OverlayPanel(poster)
    panel.recordingURL = url
    panel.savedAutomatically = true
    let view = NSHostingView(
      rootView: RecordingCard(image: poster, pixels: cg, gif: gif) {
        [weak self, weak panel] action in
        guard let self, let panel else { return }
        switch action {
        case .focus, .unfocus: self.hoverPreview(panel, inside: action == .focus)
        case .tuck: self.tuckPreviews(from: panel, origin: panel.frame.origin)
        case .dismiss: self.closeOverlay(panel)
        case .save: NSWorkspace.shared.activateFileViewerSelecting([project ?? url])
        case .copy:
          NSPasteboard.general.clearContents()
          if NSPasteboard.general.writeObjects([url as NSURL]) { self.closeOverlay(panel) }
        case .annotate:
          if gif {
            NSWorkspace.shared.open(url)
          } else if let project {
            self.editVideo(project)
          } else {
            self.editVideo(url, clicks: clicks, pointer: pointer)
          }
          self.closeOverlay(panel)
        default: break
        }
      })
    view.sizingOptions = []
    panel.contentView = view
    panel.setContentSize(PreviewStack().size)
    presentPreview(panel, image: cg, sourceRect: source ?? PreviewTransition.fallback(for: poster))
    return panel
  }
}

private struct RecordingCard: View {
  let image: NSImage
  let pixels: CGImage
  let gif: Bool
  let perform: (QuickAction) -> Void
  @State private var hover = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
    ZStack {
      Image(nsImage: image).resizable().scaledToFit()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black).clipShape(RoundedRectangle(cornerRadius: 11)).padding(4)
      Image(systemName: "play.fill").foregroundStyle(.white).padding(9)
        .background(.black.opacity(0.55), in: Circle()).allowsHitTesting(false)
      ScreenshotDrag(
        render: { pixels }, edit: { perform(.annotate) },
        dropped: { option in
          if option != UserDefaults.standard.bool(forKey: "closeAfterDrag") { perform(.dismiss) }
        })
      if hover || NSWorkspace.shared.isVoiceOverEnabled {
        PreviewControls(
          perform: perform, privacy: EmptyView(), more: EmptyView(),
          recording: gif ? .gif : .video)
      }
    }
    .background(.regularMaterial, in: shape).clipShape(shape)
    .onHover { inside in
      hover = inside
      perform(inside ? .focus : .unfocus)
    }
  }
}
