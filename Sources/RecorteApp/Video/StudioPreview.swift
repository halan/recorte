import MacAdapters
import AVKit
import SwiftUI
import VideoStudio

func movieSwatch(_ code: String) -> Color {
  let rgb = Int(code, radix: 16) ?? 0
  return Color(
    .sRGB, red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
    blue: Double(rgb & 255) / 255)
}

private struct MovieSurface: NSViewRepresentable {
  let player: AVPlayer

  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    let layer = AVPlayerLayer(player: player)
    layer.videoGravity = .resizeAspect
    view.layer = layer
    view.wantsLayer = true
    return view
  }
  func updateNSView(_ view: NSView, context: Context) {}
  static func dismantleNSView(_ view: NSView, coordinator: ()) {
    (view.layer as? AVPlayerLayer)?.player?.pause()
    (view.layer as? AVPlayerLayer)?.player = nil
  }
}

struct StudioPreview: View {
  let player: AVPlayer
  let poster: NSImage?
  let pixels: CGSize
  let position: Double
  @Binding var settings: RenderSettings
  let focus: ZoomCue?
  let editing: (Bool) -> Void
  var cameraActive = false
  var selectCamera: () -> Void = {}
  @State private var cameraOrigin: CGPoint?
  @State private var offset: CGSize?

  @ViewBuilder private func clickOverlay(size: CGSize) -> some View {
    if let track = settings.pointer,
      let point = track.position(position, start: settings.start, end: settings.end),
      let arrow = track.arrow()
    {
      let side = CGFloat(track.size) * size.width / pixels.width
      Image(decorative: arrow, scale: 1).resizable().frame(width: side, height: side)
        .position(x: point.x * size.width + side / 2, y: point.y * size.height + side / 2)
    }
    if settings.highlightClicks == true {
      let side = CGFloat(settings.clickSize ?? 48)
      ForEach(Array((settings.clicks ?? []).enumerated()), id: \.offset) { _, click in
        if position >= click.time && position <= click.time + 0.45 {
          Rectangle().strokeBorder(
            movieSwatch("FFCC00"), lineWidth: max(1, 3 * size.width / pixels.width)
          )
          .frame(
            width: side * size.width / pixels.width, height: side * size.height / pixels.height
          )
          .position(x: click.x * size.width, y: click.y * size.height)
        }
      }
    }
  }

  private func focusOverlay(_ cue: ZoomCue, size: CGSize) -> some View {
    let box = settings.focusRect(for: cue).applying(
      CGAffineTransform(scaleX: size.width, y: size.height))
    return ZStack(alignment: .topLeading) {
      Path { shape in
        shape.addRect(CGRect(origin: .zero, size: size))
        shape.addRect(box)
      }.fill(.black.opacity(0.44), style: FillStyle(eoFill: true))
      Rectangle().strokeBorder(Color.accentColor, lineWidth: 2)
        .overlay(Rectangle().strokeBorder(.white.opacity(0.8), lineWidth: 0.75))
        .frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
      ForEach(0..<4, id: \.self) { corner in
        Circle().fill(.white).overlay(Circle().stroke(Color.accentColor, lineWidth: 1.5))
          .frame(width: 8, height: 8)
          .position(
            x: corner % 2 == 0 ? box.minX : box.maxX,
            y: corner < 2 ? box.minY : box.maxY)
      }
      Label(L("Zoom") + " " + zoomValue(cue.amount), systemImage: "scope")
        .font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 4)
        .background(.regularMaterial, in: Capsule())
        .offset(
          x: min(max(4, box.minX + 5), max(4, size.width - 110)),
          y: box.minY >= 30 ? box.minY - 27 : box.maxY + 5 < size.height - 24 ? box.maxY + 5 : 6)
    }
    .frame(width: size.width, height: size.height, alignment: .topLeading)
    .contentShape(Rectangle())
    .gesture(
      DragGesture(minimumDistance: 0).onChanged { value in
        if offset == nil {
          editing(true)
          let p = value.startLocation
          offset = box.contains(p) ? CGSize(width: box.midX - p.x, height: box.midY - p.y) : .zero
        }
        settings.centerFocus(
          cue.id,
          on: CGPoint(
            x: (value.location.x + (offset?.width ?? 0)) / size.width,
            y: (value.location.y + (offset?.height ?? 0)) / size.height))
      }.onEnded { _ in
        offset = nil
        editing(false)
      }
    )
    .accessibilityLabel(L("Adjust focus"))
  }

  var body: some View {
    GeometryReader { geo in
      let pose = settings.pose(at: position)
      let frame = settings.frameSize(pixels: pixels)
      let inset = CGFloat(settings.background ? settings.padding : 0)
      let scale = min(
        geo.size.width / (frame.width + inset * 2), geo.size.height / (frame.height + inset * 2))
      let size = CGSize(width: frame.width * scale, height: frame.height * scale)
      let radius = settings.background ? CGFloat(settings.cornerRadius ?? 0) * scale : 0
      let hasShadow = settings.background && settings.shadow == true
      ZStack {
        MovieSurface(player: player)
        if let poster { Image(nsImage: poster).resizable().aspectRatio(contentMode: .fit) }
      }
      .frame(width: size.width, height: size.height)
      .overlay { clickOverlay(size: size) }
      .clipped()
      .scaleEffect(focus == nil ? pose.scale : 1, anchor: UnitPoint(x: pose.x, y: pose.y))
      .frame(width: size.width, height: size.height)
      .overlay(alignment: .topLeading) {
        if let clip = settings.overlay, position >= clip.start, position < clip.start + clip.duration {
          let time = position - clip.start
          let box = clip.box(in: frame, at: time)
          let travel = clip.travel(in: frame)
          let shape = RoundedRectangle(
            cornerRadius: box.width * scale * (clip.rounding ?? 1) / 2,
            style: .circular)
          OverlayPlayback(clip: clip, position: position, rate: player.rate)
            .id(clip.file)
            .frame(width: box.width * scale, height: box.height * scale)
            .clipShape(shape)
            .shadow(
              color: .black.opacity(clip.shade ?? 0.35), radius: box.width * scale * 0.05,
              y: box.width * scale * 0.024
            )
            .contentShape(shape)
            .onTapGesture { selectCamera() }
            .gesture(
              DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { drag in
                  guard cameraActive else { return }
                  if cameraOrigin == nil { editing(true); cameraOrigin = clip.point(at: time) }
                  guard let origin = cameraOrigin else { return }
                  settings.overlay?.move(
                    to: CGPoint(
                      x: origin.x + drag.translation.width / max(1, travel.width * scale),
                      y: origin.y + drag.translation.height / max(1, travel.height * scale)), at: time)
                }.onEnded { _ in
                  cameraOrigin = nil; editing(false)
                }
            )
            .accessibilityLabel(L("Camera"))
            .offset(x: box.minX * scale, y: box.minY * scale)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: radius, style: .circular))
      .shadow(color: .black.opacity(hasShadow ? 0.35 : 0), radius: 7 * scale, y: 6 * scale)
      .overlay { if let focus { focusOverlay(focus, size: size) } }
      .padding(inset * scale)
      .background(movieSwatch(settings.color))
      .clipped()
      .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
      .frame(width: geo.size.width, height: geo.size.height)
    }
    .padding(.horizontal, 24).padding(.top, 18)
  }
}
