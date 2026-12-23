import AVFoundation
import AppKit

/// Create a new portable source beside the take. Both inputs stay intact, so
/// undo, saved projects and other windows can continue using their own files.
enum MovieInsertion {
  static func splice(
    source: URL, recording: URL, at position: Double, pixels: CGSize,
    rate: Double
  ) async throws -> (url: URL, duration: Double) {
    let original = AVURLAsset(url: source)
    let take = AVURLAsset(url: recording)
    let end = try await original.load(.duration)
    let length = try await take.load(.duration)
    guard position.isFinite, end.seconds.isFinite, length.seconds.isFinite, length.seconds > 0
    else { throw RecordingFailure.empty }
    let cut = min(end, max(.zero, CMTime(seconds: position, preferredTimescale: 60000)))
    let timeline = AVMutableComposition()
    guard
      let video = timeline.addMutableTrack(
        withMediaType: .video,
        preferredTrackID: kCMPersistentTrackID_Invalid)
    else { throw RecordingFailure.empty }
    var audio = [AVMutableCompositionTrack]()
    var cursor = CMTime.zero
    var instructions = [AVMutableVideoCompositionInstruction]()
    let clips = [(original, CMTime.zero, cut), (take, .zero, length), (original, cut, end - cut)]
    for (asset, start, duration) in clips where duration > .zero {
      guard let input = try await asset.loadTracks(withMediaType: .video).first
      else { throw RecordingFailure.empty }
      let range = CMTimeRange(start: start, duration: duration)
      try video.insertTimeRange(range, of: input, at: cursor)
      let (natural, transform) = try await input.load(.naturalSize, .preferredTransform)
      let bounds = CGRect(origin: .zero, size: natural).applying(transform)
      guard !bounds.isEmpty else { throw RecordingFailure.empty }
      let scale = min(pixels.width / bounds.width, pixels.height / bounds.height)
      let fit = transform.concatenating(CGAffineTransform(scaleX: scale, y: scale))
        .concatenating(
          CGAffineTransform(
            translationX: pixels.width / 2 - bounds.midX * scale,
            y: pixels.height / 2 - bounds.midY * scale))
      let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: video)
      layer.setTransform(fit, at: cursor)
      let step = AVMutableVideoCompositionInstruction()
      step.timeRange = CMTimeRange(start: cursor, duration: duration)
      step.layerInstructions = [layer]
      instructions.append(step)
      for (index, track) in try await asset.loadTracks(withMediaType: .audio).enumerated() {
        let available = try await track.load(.timeRange)
        let slice = CMTimeRangeGetIntersection(range, otherRange: available)
        guard slice.duration > .zero else { continue }
        while audio.count <= index {
          guard
            let channel = timeline.addMutableTrack(
              withMediaType: .audio,
              preferredTrackID: kCMPersistentTrackID_Invalid)
          else { throw RecordingFailure.empty }
          audio.append(channel)
        }
        try audio[index].insertTimeRange(slice, of: track, at: cursor + (slice.start - start))
      }
      cursor = cursor + duration
    }
    let composition = AVMutableVideoComposition()
    composition.renderSize = pixels
    composition.frameDuration = CMTime(seconds: 1 / (rate > 0 ? rate : 30), preferredTimescale: 60000)
    composition.instructions = instructions
    guard let job = AVAssetExportSession(asset: timeline, presetName: AVAssetExportPresetHighestQuality)
    else { throw RecordingFailure.empty }
    job.videoComposition = composition
    let url = recording.deletingLastPathComponent()
      .appendingPathComponent("Recorte-\(UUID().uuidString).mov")
    do {
      if #available(macOS 15, *) {
        try await job.export(to: url, as: .mov)
      } else {
        job.outputURL = url
        job.outputFileType = .mov
        await job.export()
        guard job.status == .completed else { throw job.error ?? RecordingFailure.empty }
      }
      let duration = try await AVURLAsset(url: url).load(.duration).seconds
      guard abs(duration - cursor.seconds) < 0.12, duration > end.seconds
      else { throw RecordingFailure.empty }
      return (url, duration)
    } catch {
      try? FileManager.default.removeItem(at: url)
      throw error
    }
  }
}

extension AppController {
  func recordIntoMovie(_ window: NSWindow, done: @escaping (URL?) -> Void) {
    guard !busy, picker == nil, recorder == nil, scroll == nil, ensureScreenAccess()
    else { done(nil); return }
    window.orderOut(nil)
    let area = makeAreaPicker()
    area.recording = true
    area.recordingInsertion = true
    area.chosenMode = .record
    picker = area
    let finish: (URL?) -> Void = { [weak self, weak window] url in
      guard let self, let window, self.windows.openWindows.contains(window) else { return }
      self.windows.present(window)
      done(url)
    }
    area.start(scrolling: false) { [weak self, weak area] box, screen in
      guard let self, let area, self.picker === area else { return }
      self.picker = nil
      guard let box, let screen, area.recordingMode != nil,
        let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
      else { finish(nil); return }
      let target = RecordingTarget(
        box, display: display.uint32Value,
        window: area.recordingWindow, mode: .video, camera: area.cameraEnabled, timing: area.timing)
      let session = RecordingSession(target: target, owner: self, preview: area.recordingInputs?.bubble) {
        [weak self] result in
        switch result {
        case .failure(let error):
          finish(nil)
          if !(error is CancellationError) { NSApp.presentError(error) }
        case .success(let url):
          Task { @MainActor in
            if UserDefaults.standard.bool(forKey: "preview"),
              let panel = await self?.recordingPreview(
                url,
                from:
                  PreviewTransition.screenRect(box, primaryTop: NSScreen.screens.first?.frame.maxY ?? 0),
                clicks: [])
            {
              await panel.waitForArrival()
            }
            finish(url)
          }
        }
      }
      self.recorder = session
      session.begin()
    }
  }
}
