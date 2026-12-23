#if DEBUG
  import AVFoundation
  import AppKit
  import VideoStudio
  import MacAdapters
  import SwiftUI
  @testable import RecorteApp

  @MainActor private func verifyCameraDrag(_ settings: RenderSettings) async {
    var state = settings
    var edits = [Bool]()
    let preview = StudioPreview(
      player: AVPlayer(), poster: nil, pixels: CGSize(width: 400, height: 300),
      position: 0, settings: Binding(get: { state }, set: { state = $0 }), focus: nil,
      editing: { edits.append($0) }, cameraActive: true)
    let panel = NSWindow(
      contentRect: CGRect(x: 120, y: 120, width: 448, height: 318),
      styleMask: [.borderless], backing: .buffered, defer: false)
    panel.isReleasedWhenClosed = false
    panel.contentView = NSHostingView(rootView: preview.frame(width: 448, height: 318))
    panel.orderFrontRegardless()
    defer { panel.close() }
    try? await Task.sleep(for: .milliseconds(250))
    let box = settings.overlay!.box(in: CGSize(width: 400, height: 300), at: 0)
    func mouse(_ kind: NSEvent.EventType, _ dx: CGFloat) {
      let p = CGPoint(x: 24 + box.midX + dx, y: 300 - box.midY)
      panel.sendEvent(
        NSEvent.mouseEvent(
          with: kind, location: p, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
          context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
    }
    mouse(.leftMouseDown, 0)
    mouse(.leftMouseDragged, -10)
    mouse(.leftMouseDragged, -120)
    mouse(.leftMouseUp, -120)
    await expectEventually("Dragging the preview changes only the current camera key") {
      state.overlay!.point(at: 0).x < 0.8 && state.overlay!.frames.count == 3
        && state.overlay!.frames.last == settings.overlay!.frames.last && edits == [true, false]
    }
  }

  @MainActor func cameraAvatar() -> NSImage {
    let card = NSImage(size: CGSize(width: 824, height: 406))
    card.lockFocus()
    NSColor(srgbRed: 0.19, green: 0.18, blue: 0.48, alpha: 1).setFill()
    CGRect(origin: .zero, size: card.size).fill()
    NSColor(srgbRed: 0.57, green: 0.87, blue: 0.82, alpha: 1).setFill()
    NSBezierPath(ovalIn: CGRect(x: 338, y: 178, width: 148, height: 160)).fill()
    NSBezierPath(ovalIn: CGRect(x: 264, y: -92, width: 296, height: 240)).fill()
    card.unlockFocus()
    return card
  }

  @MainActor func cameraProject(_ source: URL) async throws -> URL {
    let camera = try await makeStudioFixture(cameraAvatar())
    let folder = dir.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let lesson = folder.appendingPathComponent("Making a print.mov")
    try FileManager.default.copyItem(at: source, to: lesson)
    let project = folder.appendingPathComponent("overlay-demo.recortevideo")
    var settings = RenderSettings(end: 2.8)
    settings.overlay = VideoOverlay(url: camera, start: 0, duration: 2.8)
    settings.overlay?.move(to: CGPoint(x: 1, y: 1), at: 0, motion: .smooth)
    settings.overlay?.move(to: CGPoint(x: 0, y: 1), at: 1.25, motion: .hold)
    settings.overlay?.move(to: CGPoint(x: 0, y: 0), at: 2.25)
    await verifyCameraDrag(settings)
    try MovieProjectStore.save(settings, source: lesson, to: project)
    return project
  }

  /// A short, silent movie generated entirely from the synthetic test image.
  @MainActor
  func makeStudioFixture(_ image: NSImage) async throws -> URL {
    let url = dir.appendingPathComponent("Studio-\(UUID().uuidString).mov")
    guard let frame = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 824, AVVideoHeightKey: 406,
      ])
    let pixelFormat = kCVPixelFormatType_32BGRA
    let frames = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
        kCVPixelBufferWidthKey as String: 824,
        kCVPixelBufferHeightKey as String: 406,
      ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    writer.startSession(atSourceTime: .zero)
    var storage: CVPixelBuffer?
    guard let pool = frames.pixelBufferPool,
      CVPixelBufferPoolCreatePixelBuffer(nil, pool, &storage) == kCVReturnSuccess,
      let buffer = storage
    else { throw CocoaError(.fileWriteUnknown) }
    CVPixelBufferLockBaseAddress(buffer, [])
    let bitmap = CGContext(
      data: CVPixelBufferGetBaseAddress(buffer), width: 824, height: 406,
      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
        | CGImageAlphaInfo.premultipliedFirst.rawValue)
    bitmap?.draw(frame, in: CGRect(x: 0, y: 0, width: 824, height: 406))
    CVPixelBufferUnlockBaseAddress(buffer, [])
    for index in 0..<24 {
      if !input.isReadyForMoreMediaData {
        await expectEventually("Video input is ready", log: false) { input.isReadyForMoreMediaData }
      }
      guard frames.append(buffer, withPresentationTime: CMTime(value: Int64(index), timescale: 8))
      else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
    input.markAsFinished()
    await writer.finishWriting()
    guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    return url
  }
#endif
