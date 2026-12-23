import AVFoundation

/// A restart is provisional until the recorder confirms the new take.
struct RecordingTake {
  private(set) var parts: [URL] = []
  private(set) var replacing = false

  mutating func append(_ url: URL) { parts.append(url) }
  mutating func requestRestart() { replacing = true }
  mutating func started() {
    guard replacing else { return }
    replacing = false
    discardParts()
  }
  mutating func joined() {
    // The single-part join returns its input as the final movie.
    if parts.count > 1 { discardParts() } else { parts.removeAll() }
  }
  private mutating func discardParts() {
    for file in parts { try? FileManager.default.removeItem(at: file) }
    parts.removeAll()
  }
}

/// Keep one continuous track per input, even when the encoder changes between takes.
enum RecordingParts {
  static func join(_ parts: [URL], matching screenParts: [URL]? = nil) async throws -> URL {
    guard let first = parts.first else { throw RecordingFailure.empty }
    if let screenParts {
      guard screenParts.count == parts.count else { throw RecordingFailure.empty }
    } else if parts.count == 1 {
      return first
    }
    let composition = AVMutableComposition()
    var outputs: [AVMutableCompositionTrack] = []
    var cursor = CMTime.zero
    for (index, part) in parts.enumerated() {
      let asset = AVURLAsset(url: part)
      let duration = try await asset.load(.duration)
      guard duration.seconds.isFinite, duration.seconds > 0,
        let video = try await asset.loadTracks(withMediaType: .video).first
      else { throw RecordingFailure.empty }
      let tracks = [video] + (try await asset.loadTracks(withMediaType: .audio))
      if outputs.isEmpty {
        for track in tracks {
          guard
            let output = composition.addMutableTrack(
              withMediaType: track.mediaType, preferredTrackID: kCMPersistentTrackID_Invalid)
          else { throw RecordingFailure.empty }
          outputs.append(output)
        }
      }
      guard tracks.count == outputs.count else { throw RecordingFailure.empty }
      for (input, output) in zip(tracks, outputs) {
        let time = try await input.load(.timeRange)
        let range = CMTimeRangeGetIntersection(
          time, otherRange: CMTimeRange(start: .zero, duration: duration))
        guard range.duration.seconds > 0 else { throw RecordingFailure.empty }
        try output.insertTimeRange(range, of: input, at: CMTimeAdd(cursor, range.start))
      }
      if let screenParts {
        // Match every segment boundary, so small device startup offsets never
        // accumulate across pauses. The camera contains video only.
        let length = try await AVURLAsset(url: screenParts[index]).load(.duration)
        guard length.seconds.isFinite, length.seconds > 0, tracks.count == 1 else {
          throw RecordingFailure.empty
        }
        let segment = CMTimeRange(start: cursor, duration: duration)
        outputs[0].scaleTimeRange(segment, toDuration: length)
        cursor = CMTimeAdd(cursor, length)
      } else {
        cursor = CMTimeAdd(cursor, duration)
      }
    }
    let destination = first.deletingLastPathComponent()
      .appendingPathComponent(".Recorte-" + UUID().uuidString)
      .appendingPathExtension(first.pathExtension)
    guard let job = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough)
    else { throw RecordingFailure.empty }
    let type: AVFileType = first.pathExtension == "mov" ? .mov : .mp4
    do {
      if #available(macOS 15, *) {
        try await job.export(to: destination, as: type)
      } else {
        job.outputURL = destination
        job.outputFileType = type
        await job.export()
        guard job.status == .completed else { throw job.error ?? RecordingFailure.empty }
      }
      let result = AVURLAsset(url: destination)
      let video = try await result.loadTracks(withMediaType: .video)
      let audio = try await result.loadTracks(withMediaType: .audio)
      guard video.count == 1, audio.count + 1 == outputs.count,
        abs(try await result.load(.duration).seconds - cursor.seconds) < 0.1
      else { throw RecordingFailure.empty }
      return destination
    } catch {
      try? FileManager.default.removeItem(at: destination)
      throw error
    }
  }
}
