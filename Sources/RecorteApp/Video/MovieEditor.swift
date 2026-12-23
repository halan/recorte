import AVKit
import MacAdapters
import SwiftUI
import UniformTypeIdentifiers
import VideoStudio

struct MovieEditor: View {
  @ObservedObject private var document: Document
  var source: URL { document.source }
  var duration: Double { document.duration }
  private var settings: RenderSettings {
    get { document.settings }
    nonmutating set { document.settings = newValue }
  }
  private final class Document: ObservableObject {
    var temporaryTakes: [URL] = []
    deinit {
      for url in temporaryTakes { try? FileManager.default.removeItem(at: url) }
    }
    @Published var source: URL
    @Published var duration: Double
    @Published var settings: RenderSettings
    @Published var undo: [Revision] = []
    @Published var redo: [Revision] = []
    init(_ source: URL, _ duration: Double, _ settings: RenderSettings) {
      self.source = source
      self.duration = duration
      self.settings = settings
    }
  }
  let exportImage: (NSImage, URL, Double) -> Void
  let record: (@escaping (URL?) -> Void) -> Void
  let titleChanged: (URL) -> Void
  @State private var inserting = false
  @State private var extraction: Task<Void, Never>?
  private struct Revision {
    let url: URL
    let duration, position: Double
    let settings: RenderSettings
  }
  let pixels: CGSize
  let rate: Double
  let player: AVPlayer
  @State private var tool = StudioTool.zoom
  @State private var framing = true
  @State private var gestureStart: RenderSettings?
  @State private var position = 0.0
  @State private var frames: [NSImage] = []
  @State private var selected: UUID?
  @State private var playing = false
  private enum ExportPhase {
    case idle, encoding(MovieExport), cancelling(MovieExport)
    var job: MovieExport? {
      switch self {
      case .idle: nil
      case .encoding(let job), .cancelling(let job): job
      }
    }
  }
  @State private var exportPhase = ExportPhase.idle
  private var running: MovieExport? { exportPhase.job }
  @State var status = ""
  @State private var observer: Any?
  @State private var poster: NSImage?
  @State private var frameRequest = UUID()
  @State private var generator: AVAssetImageGenerator

  init(
    _ url: URL, _ seconds: Double, pixels: CGSize, rate: Double, settings: RenderSettings,
    exportImage: @escaping (NSImage, URL, Double) -> Void,
    record: @escaping (@escaping (URL?) -> Void) -> Void,
    titleChanged: @escaping (URL) -> Void
  ) {
    self.exportImage = exportImage
    self.record = record
    self.titleChanged = titleChanged
    document = Document(url, seconds, settings)
    if settings.overlay != nil { _tool = State(initialValue: .camera) }
    self.pixels = pixels
    self.rate = rate
    player = AVPlayer(url: url)
    let first = settings.orderedCues.first { $0.start >= settings.start && $0.end <= settings.end }
    _selected = State(initialValue: first?.id)
    _position = State(initialValue: first.map { ($0.start + $0.end) / 2 } ?? settings.start)
    let images = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    images.appliesPreferredTrackTransform = true
    images.maximumSize = CGSize(width: 1920, height: 1080)
    images.requestedTimeToleranceBefore = .zero
    images.requestedTimeToleranceAfter = .zero
    _generator = State(initialValue: images)
  }

  private func time(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: 60000) }

  private func seek(_ seconds: Double) {
    player.pause()
    playing = false
    position = min(duration, max(0, seconds))
    player.currentItem?.forwardPlaybackEndTime = .invalid
    let t = time(min(position, max(0, duration - 1 / max(1, rate))))
    player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
    let request = UUID()
    frameRequest = request
    generator.cancelAllCGImageGeneration()
    generator.generateCGImageAsynchronously(for: t) { image, _, _ in
      guard let image else { return }
      Task { @MainActor in
        guard frameRequest == request else { return }
        poster = NSImage(cgImage: image, size: .zero)
      }
    }
  }

  private func play() {
    if playing {
      seek(position)
      return
    }
    if position < settings.start || position >= settings.end - 0.02 { seek(settings.start) }
    player.currentItem?.forwardPlaybackEndTime = time(settings.end)
    player.isMuted = settings.mute || settings.gif
    player.rate = Float(settings.speed)
    playing = true
  }

  private func choose(_ cue: ZoomCue) {
    tool = .zoom
    framing = true
    selected = cue.id
    seek((cue.start + cue.end) / 2)
    status = ""
  }

  private func add(_ t: Double) {
    let original = settings
    if let id = settings.addZoom(at: min(settings.end, max(settings.start, t))),
      let cue = settings.cue(id)
    {
      remember(original)
      choose(cue)
    } else {
      status = L("Choose an empty section of the zoom track.")
    }
  }

  private func remember(_ value: RenderSettings) {
    document.undo.append(Revision(url: source, duration: duration, position: position, settings: value))
    if document.undo.count > 60 { document.undo.removeFirst() }
    document.redo.removeAll()
  }

  private func editing(_ active: Bool) {
    if active {
      if gestureStart == nil { gestureStart = settings }
    } else if let gestureStart {
      if gestureStart != settings { remember(gestureStart) }
      self.gestureStart = nil
    }
  }

  private var changes: Binding<RenderSettings> {
    Binding(
      get: { settings },
      set: { next in
        let previous = settings
        settings = next
        if gestureStart == nil && previous != next { remember(previous) }
      })
  }

  func restore(_ forward: Bool) {
    guard !inserting else { return }
    guard let previous = forward ? document.redo.popLast() : document.undo.popLast() else { return }
    let current = Revision(url: source, duration: duration, position: position, settings: settings)
    if forward { document.undo.append(current) } else { document.redo.append(current) }
    settings = previous.settings
    if source != previous.url {
      loadSource(previous.url, length: previous.duration, at: previous.position)
      return
    }
    if tool == .camera {
      seek(previous.position)
    } else if let selected, let cue = settings.cue(selected) {
      seek((cue.start + cue.end) / 2)
    } else {
      seek(min(settings.end, max(settings.start, position)))
    }
  }

  private func loadSource(_ url: URL, length: Double, at time: Double) {
    player.pause()
    playing = false
    frameRequest = UUID()
    generator.cancelAllCGImageGeneration()
    document.source = url
    document.duration = length
    selected = nil
    titleChanged(url)
    poster = nil
    frames = []
    player.replaceCurrentItem(with: AVPlayerItem(url: url))
    let images = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    images.appliesPreferredTrackTransform = true
    images.maximumSize = CGSize(width: 1920, height: 1080)
    images.requestedTimeToleranceBefore = .zero
    images.requestedTimeToleranceAfter = .zero
    generator = images
    seek(time)
  }

  private var playhead: Double {
    let current = player.currentTime().seconds
    return playing && current.isFinite ? current : position
  }

  func exportFrame(at seconds: Double) async throws {
    let url = source
    let images = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    images.appliesPreferredTrackTransform = true
    images.requestedTimeToleranceBefore = .zero
    images.requestedTimeToleranceAfter = .zero
    let t = time(min(max(0, seconds), max(0, duration - 1 / max(1, rate))))
    let result = try await images.image(at: t)
    try Task.checkCancellation()
    exportImage(NSImage(cgImage: result.image, size: .zero), url, result.actualTime.seconds)
  }

  private func exportCurrentFrame() {
    let timestamp = playhead
    seek(timestamp)
    extraction = Task { @MainActor in
      defer { extraction = nil }
      do { try await exportFrame(at: timestamp) } catch { if !Task.isCancelled { NSApp.presentError(error) } }
    }
  }

  func insert(_ recording: URL, at position: Double) async throws {
    let result = try await MovieInsertion.splice(
      source: source, recording: recording,
      at: position, pixels: pixels, rate: rate)
    var next = settings
    next.insert(at: position, adding: result.duration - duration, duration: result.duration)
    guard next.valid(for: result.duration) else { throw RecordingFailure.empty }
    remember(settings)
    settings = next
    loadSource(result.url, length: result.duration, at: position)
  }

  private func insertRecording() {
    let point = min(settings.end, max(settings.start, playhead))
    seek(point)
    inserting = true
    record { url in
      guard let url else { inserting = false; return }
      status = L("Inserting recording…")
      Task { @MainActor in
        defer { inserting = false; status = "" }
        do { try await insert(url, at: point) } catch { NSApp.presentError(error) }
      }
    }
  }

  private var selection: ZoomCue? { selected.flatMap(settings.cue) }

  private func selectTool(_ next: StudioTool) {
    tool = next
    if next == .camera { seek(playhead) }
    if next == .zoom, let cue = selection ?? settings.orderedCues.first { choose(cue) }
  }

  private var header: some View {
    HStack(spacing: 12) {
      Image(systemName: "film.stack.fill").font(.title2).foregroundStyle(Color.accentColor)
      VStack(alignment: .leading, spacing: 1) {
        Text(verbatim: source.deletingPathExtension().lastPathComponent)
          .font(.headline).lineLimit(1).truncationMode(.middle)
        Text(L("Video Editor")).font(.caption).foregroundStyle(.secondary)
      }.frame(maxWidth: 230, alignment: .leading).layoutPriority(-1)
      Button {
        restore(false)
      } label: {
        Image(systemName: "arrow.uturn.backward")
      }
      .buttonStyle(.borderless).disabled(document.undo.isEmpty).keyboardShortcut("z").help(L("Undo"))
      .accessibilityLabel(L("Undo"))
      Button {
        restore(true)
      } label: {
        Image(systemName: "arrow.uturn.forward")
      }
      .buttonStyle(.borderless).disabled(document.redo.isEmpty).keyboardShortcut(
        "z", modifiers: [.command, .shift]
      ).help(L("Redo")).accessibilityLabel(L("Redo"))
      Divider().frame(height: 20)
      OverlayControls(
        overlay: changes.overlay, position: position, end: settings.end,
        retainTake: { document.temporaryTakes.append($0) }
      ) { seek(position) }
      .disabled(running != nil || extraction != nil)
      Button {
        insertRecording()
      } label: {
        ViewThatFits {
          Label(L("Insert recording"), systemImage: "record.circle").fixedSize()
          Image(systemName: "record.circle")
        }.foregroundStyle(.red)
      }.help(L("Insert recording")).accessibilityLabel(L("Insert recording")).guide(.recording)
        .disabled(running != nil || extraction != nil)
      Button {
        exportCurrentFrame()
      } label: {
        ViewThatFits {
          Label(L("Export frame"), systemImage: "photo").fixedSize()
          Image(systemName: "photo")
        }
      }.help(L("Export frame")).accessibilityLabel(L("Export frame")).guide(.frame).disabled(
        extraction != nil)
      Spacer(minLength: 0)
      if !status.isEmpty {
        Text(status).lineLimit(2).font(.caption).help(status)
      } else {
        ViewThatFits {
          Text(
            verbatim:
              "\(Int(pixels.width)) × \(Int(pixels.height)) · \(rate.formatted(.number.precision(.fractionLength(0...2)))) fps"
          )
          .foregroundStyle(.secondary).monospacedDigit()
          EmptyView()
        }
      }
      if let running {
        ProgressView().controlSize(.small)
        Button(L("Cancel")) {
          guard case .encoding = exportPhase else { return }
          exportPhase = .cancelling(running)
          running.cancel()
        }
      } else {
        Button(L("Save project…")) { saveProject() }.fixedSize().keyboardShortcut("s")
        Button {
          if tool == .output { export() } else { tool = .output }
        } label: {
          Label(L("Export…"), systemImage: "square.and.arrow.up")
        }.buttonStyle(.borderedProminent)
      }
    }.padding(.horizontal, 18).frame(height: 54).background(.bar)
  }

  private var tools: some View {
    ScrollView(.vertical) {
      VStack(spacing: 5) {
        ForEach(StudioTool.allCases.filter { $0 != .camera || settings.overlay != nil }, id: \.self) { item in
          Button {
            selectTool(item)
          } label: {
            VStack(spacing: 5) {
              Image(systemName: item.icon).font(.title2)
              Text(item.label).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
            }.frame(width: 77, height: 52).contentShape(Rectangle())
              .background(
                Color.accentColor.opacity(item == tool ? 0.22 : 0),
                in: RoundedRectangle(cornerRadius: 10))
          }.buttonStyle(.plain).help(item.label)
            .foregroundStyle(item == tool ? Color.accentColor : Color.primary)
            .accessibilityAddTraits(item == tool ? .isSelected : [])
        }
      }.padding(.vertical, 10).frame(maxWidth: .infinity)
    }.frame(width: 89).background(.bar)
  }

  private var playback: some View {
    HStack {
      ViewThatFits {
        Text(verbatim: movieTime(position) + " / " + movieTime(duration))
        Text(verbatim: movieTime(position))
      }.font(.caption.monospacedDigit()).frame(maxWidth: .infinity, alignment: .leading)
      HStack(spacing: 12) {
        Button {
          seek(settings.start)
        } label: {
          Image(systemName: "backward.end.fill")
        }
        .accessibilityLabel(L("Start")).help(L("Start"))
        Button {
          play()
        } label: {
          Image(systemName: playing ? "pause.fill" : "play.fill").font(.title3)
            .frame(width: 34, height: 34).background(.regularMaterial, in: Circle())
        }.keyboardShortcut(.space, modifiers: []).help(L("Preview clip")).accessibilityLabel(
          L("Preview clip"))
        Button {
          seek(settings.end)
        } label: {
          Image(systemName: "forward.end.fill")
        }
        .accessibilityLabel(L("End")).help(L("End"))
      }.buttonStyle(.plain)
      HStack(spacing: 8) {
        Button {
          changes.wrappedValue.mute.toggle()
        } label: {
          Image(
            systemName: settings.mute || settings.gif ? "speaker.slash.fill" : "speaker.wave.2.fill"
          )
        }.buttonStyle(.plain).disabled(settings.gif).help(L("Mute")).accessibilityLabel(L("Mute"))
        Picker(L("Speed"), selection: changes.speed) {
          ForEach([0.5, 1, 1.5, 2], id: \.self) { Text(verbatim: zoomValue($0)).tag($0) }
        }.labelsHidden().fixedSize()
      }.frame(maxWidth: .infinity, alignment: .trailing)
    }.padding(.horizontal, 14).frame(height: 54)
  }

  private var focus: ZoomCue? {
    guard !playing, framing, tool == .zoom, let cue = selection,
      position >= cue.start && position <= cue.end
    else { return nil }
    return cue
  }

  private var workspace: some View {
    HStack(spacing: 0) {
      tools
      Divider()
      VStack(spacing: 0) {
        StudioPreview(
          player: player, poster: playing ? nil : poster, pixels: pixels, position: position,
          settings: changes, focus: focus, editing: editing, cameraActive: tool == .camera && !playing,
          selectCamera: {
            seek(position); tool = .camera
          })
        playback
      }.background(Color(nsColor: .underPageBackgroundColor))
      Divider()
      StudioInspector(
        settings: changes, framing: $framing, tool: tool, cue: selection, duration: duration,
        position: position, seek: seek, choose: choose, editing: editing, export: export,
        exporting: running != nil
      )
      .disabled(tool == .camera && playing)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      Divider()
      workspace
      Divider()
      MovieTimeline(
        settings: changes, duration: duration, position: position, frames: frames,
        selected: selected,
        seek: { t in
          selected = settings.orderedCues.first { t >= $0.start && t <= $0.end }?.id
          seek(t)
        }, choose: choose, add: add, selectTool: selectTool, editing: editing)
    }.frame(minWidth: 840, minHeight: 590).background(Color(nsColor: .windowBackgroundColor))
      .environment(\.colorScheme, .dark)
      .onChange(of: framing) { _, active in
        if active, let selection { choose(selection) }
      }
      .onChange(of: settings.speed) { _, _ in if playing { player.rate = Float(settings.speed) } }
      .onChange(of: settings.overlay?.file) { _, file in
        if file != nil { tool = .camera } else if tool == .camera { tool = .trim }
      }
      .onChange(of: settings.mute) { _, _ in player.isMuted = settings.mute || settings.gif }
      .onChange(of: settings.gif) { _, _ in player.isMuted = settings.mute || settings.gif }
      .onAppear {
        seek(position)
        observer = player.addPeriodicTimeObserver(forInterval: time(1 / 30), queue: .main) { t in
          MainActor.assumeIsolated {
            guard playing, t.seconds.isFinite else { return }
            position = t.seconds
            if tool == .zoom,
              let current = settings.cues.first(where: { t.seconds >= $0.start && t.seconds < $0.end }
              )
            {
              selected = current.id
            }
            if position >= settings.end - 0.016 || player.rate == 0 { seek(position) }
          }
        }
      }
      .disabled(inserting)
      .task(id: source) {
        let thumbnails = AVAssetImageGenerator(asset: AVURLAsset(url: source))
        thumbnails.appliesPreferredTrackTransform = true
        thumbnails.maximumSize = CGSize(width: 240, height: 160)
        var images: [NSImage] = []
        for index in 0..<14 {
          if Task.isCancelled { return }
          if let result = try? await thumbnails.image(
            at: time(duration * (Double(index) + 0.5) / 14))
          {
            images.append(NSImage(cgImage: result.image, size: .zero))
          }
        }
        if !Task.isCancelled { frames = images }
      }
      .onDisappear {
        extraction?.cancel()
        player.pause()
        frameRequest = UUID()
        generator.cancelAllCGImageGeneration()
        if let observer {
          player.removeTimeObserver(observer)
          self.observer = nil
        }
      }
  }

  func saveProject() {
    let panel = NSSavePanel()
    if !(settings.clicks ?? []).isEmpty {
      panel.message = L("The project includes click positions and times.")
    }
    if settings.pointer != nil {
      panel.message = L("The project includes pointer positions and times.")
    }
    if settings.overlay != nil {
      panel.message = [
        panel.message, L("Keep the full overlay video beside the project. External clips are copied here."),
      ].joined(separator: " ")
    }
    panel.directoryURL = source.deletingLastPathComponent()
    panel.nameFieldStringValue = source.deletingPathExtension().lastPathComponent + ".recortevideo"
    panel.allowedContentTypes = [UTType(filenameExtension: "recortevideo")!]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try MovieProjectStore.save(settings, source: source, to: url)
      status = L("Project saved")
    } catch MovieProjectStore.Failure.invalidLocation {
      info(L("Save the project beside its original movie."))
    } catch { NSApp.presentError(error) }
  }

  func export() {
    guard running == nil else { return }
    seek(position)
    guard let job = MovieExport() else {
      info(L("Install FFmpeg to export video."))
      return
    }
    let panel = NSSavePanel()
    panel.allowedContentTypes = settings.gif ? [.gif] : [.mpeg4Movie]
    panel.nameFieldStringValue = L("Edited Recorte") + "." + (settings.gif ? "gif" : "mp4")
    guard panel.runModal() == .OK, let destination = panel.url else { return }
    do {
      try job.start(
        source: source, destination: destination, settings: settings, pixels: pixels, rate: rate
      ) { result in
        exportPhase = .idle
        switch result {
        case .success(let url):
          status = L("Exported · %@", url.lastPathComponent)
          NSWorkspace.shared.activateFileViewerSelecting([url])
        case .failure(MovieExport.Failure.interrupted):
          status = L("Export interrupted or file incompatible.")
        case .failure(let error): NSApp.presentError(error)
        }
      }
      exportPhase = .encoding(job)
      status = L("Exporting…")
    } catch MovieExport.Failure.sameFile {
      info(L("Choose another name to preserve the original."))
    } catch { NSApp.presentError(error) }
  }
}
