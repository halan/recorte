import AVKit
import SwiftUI
import UniformTypeIdentifiers
import VideoStudio

@MainActor private final class CameraTake: NSObject, AVCaptureFileOutputRecordingDelegate {
  let input = CameraInput()
  @MainActor var finish: ((Result<URL, Error>) -> Void)?

  nonisolated func fileOutput(
    _ output: AVCaptureFileOutput, didFinishRecordingTo file: URL,
    from connections: [AVCaptureConnection], error: Error?
  ) {
    Task { @MainActor in
      if self.finish == nil || error != nil { try? FileManager.default.removeItem(at: file) }
      self.finish?(error.map { .failure($0) } ?? .success(file))
      self.finish = nil
    }
  }
}

/// Mask the native layer as well as SwiftUI's poster. A player can present
/// video outside a SwiftUI clip when it uses hardware-backed surfaces.
private final class RoundVideoView: NSView {
  let video: CALayer
  private let crop = CAShapeLayer()
  var rounding: CGFloat = 1 { didSet { needsLayout = true } }
  init(video: CALayer) {
    self.video = video
    super.init(frame: .zero)
    wantsLayer = true
    layer?.addSublayer(video)
    layer?.mask = crop
  }
  required init?(coder: NSCoder) { nil }
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    video.frame = bounds
    crop.frame = bounds
    let radius = bounds.width * rounding / 2
    crop.path = CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
    CATransaction.commit()
  }
}

private struct LiveView: NSViewRepresentable {
  let input: CameraInput
  func makeNSView(context: Context) -> NSView {
    let preview = AVCaptureVideoPreviewLayer(session: input.session)
    preview.videoGravity = .resizeAspectFill
    if let connection = preview.connection, connection.isVideoMirroringSupported {
      connection.automaticallyAdjustsVideoMirroring = false
      connection.isVideoMirrored = false
    }
    return RoundVideoView(video: preview)
  }
  func updateNSView(_ view: NSView, context: Context) {}
}

private struct CameraSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var take = CameraTake()
  @State private var ready = false
  @State private var recording = false
  @State private var saving = false
  let use: (URL) -> Void

  var body: some View {
    VStack(spacing: 16) {
      Text(L("Camera overlay")).font(.headline)
      Group {
        if ready {
          LiveView(input: take.input).clipShape(Circle()).shadow(
            color: .black.opacity(0.35), radius: 12, y: 6)
        } else {
          ProgressView()
        }
      }.frame(width: 240, height: 240)
      HStack {
        Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction).disabled(saving)
        Button(recording ? L("Stop") : L("Start")) {
          if recording {
            saving = true
            take.input.movie.stopRecording()
          } else {
            let url = FileManager.default.temporaryDirectory
              .appendingPathComponent(UUID().uuidString + ".mov")
            take.finish = { result in
              dismiss()
              switch result {
              case .success(let file): use(file)
              case .failure(let error): NSApp.presentError(error)
              }
            }
            take.input.movie.startRecording(to: url, recordingDelegate: take)
            recording = true
          }
        }.keyboardShortcut(.defaultAction).disabled(!ready || saving)
          .buttonStyle(.borderedProminent).tint(recording ? .red : .accentColor)
      }
    }.padding(24)
      .task {
        do {
          try await take.input.start(recordable: true)
          ready = true
        } catch {
          if !Task.isCancelled { dismiss(); NSApp.presentError(error) }
        }
      }
      .onDisappear {
        take.finish = nil
        take.input.stop()
      }
  }
}

struct OverlayControls: View {
  @Binding var overlay: VideoOverlay?
  let position: Double
  let end: Double
  let retainTake: (URL) -> Void
  let pause: () -> Void
  @State private var showCamera = false
  @State private var anchor = 0.0

  private func attach(_ url: URL) {
    let start = anchor
    Task {
      do {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0,
          try await !asset.loadTracks(withMediaType: .video).isEmpty
        else { throw CocoaError(.fileReadCorruptFile) }
        overlay = VideoOverlay(url: url, start: start, duration: duration)
      } catch { NSApp.presentError(error) }
    }
  }

  var body: some View {
    Menu {
      Button(L("Add video overlay…")) {
        pause()
        anchor = position
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.quickTimeMovie, .mpeg4Movie, .init(filenameExtension: "m4v")!]
        if panel.runModal() == .OK, let url = panel.url { attach(url) }
      }.disabled(position >= end)
      Button(L("Record camera…")) {
        pause()
        anchor = position
        guard PermissionPane.camera.allowed else {
          PermissionGuide.shared.show([.camera]) { granted in
            if granted.contains(.camera), PermissionPane.camera.allowed { showCamera = true }
          }
          return
        }
        showCamera = true
      }.disabled(position >= end)
      if let layer = overlay {
        Divider()
        let t = position - layer.start
        ForEach(VideoOverlay.Corner.allCases, id: \.self) { corner in
          Button(
            corner.bottom
              ? (corner.right ? L("Bottom right") : L("Bottom left"))
              : (corner.right ? L("Top right") : L("Top left"))
          ) {
            pause()
            if layer.frames.isEmpty {
              overlay?.corner = corner
            } else {
              overlay?.move(to: CGPoint(x: corner.right ? 1 : 0, y: corner.bottom ? 1 : 0), at: t)
            }
          }.disabled(!layer.frames.isEmpty && !layer.canMove(at: t))
        }
        Button(L("Remove")) { overlay = nil }
      }
    } label: {
      Image(systemName: overlay == nil ? "person.crop.circle.badge.plus" : "person.crop.circle.fill")
    }.fixedSize().accessibilityLabel(L("Camera overlay")).help(L("Camera overlay"))
      .sheet(isPresented: $showCamera) {
        CameraSheet { url in
          retainTake(url); attach(url)
        }
      }
  }
}

struct OverlayPlayback: View {
  let clip: VideoOverlay
  let position: Double
  let rate: Float
  @State private var poster: NSImage?

  var body: some View {
    OverlayPlayer(clip: clip, position: position, rate: rate)
      .overlay {
        if rate == 0, let poster {
          Image(nsImage: poster).resizable().scaledToFill()
        }
      }
      .task(id: rate == 0 ? position : nil) {
        poster = nil
        guard rate == 0 else { return }
        let frames = AVAssetImageGenerator(asset: AVURLAsset(url: clip.url))
        frames.appliesPreferredTrackTransform = true
        frames.maximumSize = CGSize(width: 1280, height: 1280)
        frames.requestedTimeToleranceBefore = .zero
        frames.requestedTimeToleranceAfter = .zero
        let time = CMTime(seconds: position - clip.start, preferredTimescale: 60000)
        if let frame = try? await frames.image(at: time), !Task.isCancelled {
          poster = NSImage(cgImage: frame.image, size: .zero)
        }
      }
  }
}

private struct OverlayPlayer: NSViewRepresentable {
  let clip: VideoOverlay
  let position: Double
  let rate: Float

  func makeNSView(context: Context) -> NSView {
    let player = AVPlayer(url: clip.url)
    player.isMuted = true
    let layer = AVPlayerLayer(player: player)
    layer.videoGravity = .resizeAspectFill
    return RoundVideoView(video: layer)
  }

  func updateNSView(_ view: NSView, context: Context) {
    (view as? RoundVideoView)?.rounding = clip.rounding ?? 1
    guard let player = ((view as? RoundVideoView)?.video as? AVPlayerLayer)?.player else { return }
    let seconds = position - clip.start
    if rate == 0 || abs(player.currentTime().seconds - seconds) > 0.12 {
      player.seek(
        to: CMTime(seconds: seconds, preferredTimescale: 60000),
        toleranceBefore: .zero, toleranceAfter: .zero)
    }
    if player.rate != rate { player.rate = rate }
  }

  static func dismantleNSView(_ view: NSView, coordinator: ()) {
    ((view as? RoundVideoView)?.video as? AVPlayerLayer)?.player?.pause()
  }
}
