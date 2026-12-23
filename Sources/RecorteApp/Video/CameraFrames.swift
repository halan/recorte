import AVFoundation
import AppKit
import CoreImage

/// The preview is drawn from pixels, without a hardware preview layer behind the mask.
/// The editable take receives the uncropped source buffers on the capture queue.
final class CameraFrames: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
  let queue = DispatchQueue(label: "Recorte.camera.frames", qos: .userInitiated)
  private lazy var context = CIContext(options: [.cacheIntermediates: false])
  let images = AsyncStream.makeStream(of: CGImage.self, bufferingPolicy: .bufferingNewest(1))
  private var movie: CameraMovie?

  func startMovie(_ url: URL) {
    queue.async { self.movie = CameraMovie(url: url) }
  }

  func finishMovie() async throws {
    try await withCheckedThrowingContinuation { (result: CheckedContinuation<Void, Error>) in
      queue.async {
        guard let movie = self.movie else { result.resume(throwing: RecordingFailure.empty); return }
        self.movie = nil
        movie.finish(result)
      }
    }
  }

  nonisolated func captureOutput(
    _ output: AVCaptureOutput, didOutput sample: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    consume(sample)
  }

  func consume(_ sample: CMSampleBuffer) {
    dispatchPrecondition(condition: .onQueue(queue))
    guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
    movie?.append(
      sample, size: CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer)))
    let image = CIImage(cvPixelBuffer: buffer)
    let side = min(image.extent.width, image.extent.height)
    let crop = CGRect(
      x: image.extent.midX - side / 2, y: image.extent.midY - side / 2, width: side, height: side)
    let scale = min(1, 512 / side)
    let tile = image.cropped(to: crop).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    if let frame = context.createCGImage(tile, from: tile.extent) {
      images.continuation.yield(frame)
    }
  }
}

private final class CameraMovie: @unchecked Sendable {
  let url: URL
  var output: AVAssetWriter?
  var input: AVAssetWriterInput?
  var failure: Error?
  init(url: URL) { self.url = url }

  func append(_ frame: CMSampleBuffer, size: CGSize) {
    guard failure == nil else { return }
    do {
      if output == nil {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let video = AVAssetWriterInput(
          mediaType: .video,
          outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
          ])
        video.expectsMediaDataInRealTime = true
        guard writer.canAdd(video) else { throw RecordingFailure.empty }
        writer.add(video)
        guard writer.startWriting() else { throw writer.error ?? RecordingFailure.empty }
        writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(frame))
        output = writer
        input = video
      }
      if let input, input.isReadyForMoreMediaData, !input.append(frame) {
        throw output?.error ?? RecordingFailure.empty
      }
    } catch { failure = error }
  }

  func finish(_ result: CheckedContinuation<Void, Error>) {
    guard let output, output.status == .writing else {
      result.resume(throwing: failure ?? output?.error ?? RecordingFailure.empty)
      return
    }
    input?.markAsFinished()
    output.finishWriting { [self] in
      if let failure {
        result.resume(throwing: failure)
      } else if self.output?.status == .completed {
        result.resume()
      } else {
        result.resume(throwing: self.output?.error ?? RecordingFailure.empty)
      }
    }
  }
}

@MainActor final class CameraPortrait: NSView {
  var image: CGImage? { didSet { needsDisplay = true } }

  // Reserve transparent space for the drop shadow on every edge.
  static func windowFrame(for circle: CGRect) -> CGRect {
    let pad = ceil(circle.width * 0.14)
    return circle.insetBy(dx: -pad, dy: -pad)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    // A transparent panel owns its backing store. An embedded view shares the
    // drawing surface with its parent and must preserve pixels around the mask.
    if window?.contentView === self { context.clear(bounds) }
    guard let image else { return }
    Self.draw(image, in: bounds, context: context)
  }

  static func draw(_ image: CGImage, in bounds: CGRect, context: CGContext) {
    let diameter = min(bounds.width, bounds.height) / 1.28
    let circle = CGRect(
      x: bounds.midX - diameter / 2, y: bounds.midY - diameter / 2,
      width: diameter, height: diameter)
    context.saveGState()
    context.setShadow(
      offset: CGSize(width: 0, height: -diameter * 0.024), blur: diameter * 0.08,
      color: CGColor(gray: 0, alpha: 0.38))
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.fillEllipse(in: circle)
    context.restoreGState()
    context.saveGState()
    context.addEllipse(in: circle)
    context.clip()
    let scale = diameter / CGFloat(min(image.width, image.height))
    let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
    context.draw(
      image,
      in: CGRect(
        x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
        width: size.width, height: size.height))
    context.restoreGState()
  }
}
