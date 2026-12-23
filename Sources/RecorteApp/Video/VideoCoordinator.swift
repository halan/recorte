import AVKit
import MacAdapters
import SwiftUI
import VideoStudio

extension AppController {
  func editVideo(_ input: URL, clicks: [MovieClick] = [], pointer: PointerTrack? = nil) {
    Task { @MainActor in
      do {
        let (url, savedSettings) = try MovieProjectStore.load(input)
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        var settings = savedSettings ?? RenderSettings(end: duration)
        if savedSettings == nil {
          let defaults = UserDefaults.standard
          settings.videoFPS = defaults.integer(forKey: "studioFPS")
          settings.fps = defaults.object(forKey: "studioGIF") as? Int ?? 15
          settings.width = defaults.integer(forKey: "studioWidth")
          settings.mute = defaults.bool(forKey: "studioMute")
        }
        settings.addClickZooms(clicks)
        if var pointer {
          pointer.samples.removeAll { $0.time > duration }
          settings.pointer = pointer
        }
        guard duration.isFinite, duration > 0, settings.valid(for: duration),
          let track = try await asset.loadTracks(withMediaType: .video).first
        else {
          info(L("Invalid video or project. Check that the original movie is available."))
          return
        }
        let (natural, transform, rate) = try await track.load(
          .naturalSize, .preferredTransform, .nominalFrameRate)
        let rotated = natural.applying(transform)
        let pixels = CGSize(width: abs(rotated.width), height: abs(rotated.height))
        guard pixels.width > 0 && pixels.height > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let w = NSWindow(
          contentRect: NSRect(x: 0, y: 0, width: 1240, height: 785),
          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
          defer: false)
        let edit = MovieEditor(
          url, duration, pixels: pixels, rate: Double(rate), settings: settings,
          exportImage: { [weak self] image, _, timestamp in
            guard let self,
              let data = image.cgImage(forProposedRect: nil, context: nil, hints: nil)?.pngData()
            else { return }
            self.library.add(
              data, image: image, origin: CaptureDetails(application: "Recorte", frameTime: timestamp))
            self.show(image)
          },
          record: { [weak self, weak w] done in
            guard let self, let w else { done(nil); return }
            self.recordIntoMovie(w, done: done)
          },
          titleChanged: { [weak w] in w?.title = L("Video Editor · %@", $0.lastPathComponent) })
        w.isReleasedWhenClosed = false
        w.title = L("Video Editor · %@", url.lastPathComponent)
        w.appearance = NSAppearance(named: .darkAqua)
        w.contentView = NSHostingView(rootView: edit)
        w.contentMinSize = CGSize(width: 840, height: 590)
        if let visible = NSScreen.main?.visibleFrame {
          let size = CGSize(
            width: min(visible.width, w.frame.width), height: min(visible.height, w.frame.height))
          w.setFrame(NSRect(origin: w.frame.origin, size: size), display: false)
        }
        w.center()
        self.presentWindow(w)
      } catch { NSApp.presentError(error) }
    }
  }
}
