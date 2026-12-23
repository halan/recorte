import SwiftUI
import VideoStudio

func movieTime(_ seconds: Double) -> String {
  let hundredths = Int((seconds * 100).rounded())
  return String(
    format: "%02d:%02d.%02d", hundredths / 6000, hundredths / 100 % 60, hundredths % 100)
}

func timelineInterval(duration: Double, width: CGFloat) -> Double {
  let minimum = max(0.01, duration * 84 / max(width, 1))
  let magnitude = pow(10.0, floor(log10(minimum)))
  return [1.0, 2, 5, 10].map { $0 * magnitude }.first { $0 >= minimum } ?? minimum
}

struct MovieTimeline: View {
  @Binding var settings: RenderSettings
  let duration: Double
  let position: Double
  let frames: [NSImage]
  let selected: UUID?
  let seek: (Double) -> Void
  let choose: (ZoomCue) -> Void
  let add: (Double) -> Void
  let selectTool: (StudioTool) -> Void
  let editing: (Bool) -> Void
  @State private var drag: ZoomCue?
  @State private var dragEdge: RenderSettings.TrimEdge?
  @State private var trimOrigin: Double?

  private var clicks: [MovieClick] { settings.clicks ?? [] }
  private var height: CGFloat { clicks.isEmpty ? 124 : 162 }

  private func trimHandle(_ leading: Bool, unit: CGFloat) -> some View {
    let edge = leading ? settings.start : settings.end
    let side: RenderSettings.TrimEdge = leading ? .start : .end
    return RoundedRectangle(cornerRadius: 4).fill(Color.accentColor)
      .frame(width: 12, height: 54)
      .overlay(
        Image(systemName: "line.3.horizontal").font(.system(size: 9, weight: .bold))
          .rotationEffect(.degrees(90)).foregroundStyle(.white)
      )
      .frame(width: 18).contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 1, coordinateSpace: .named("movie")).onChanged { event in
          if trimOrigin == nil {
            trimOrigin = edge
            editing(true)
            selectTool(.trim)
          }
          let value = (trimOrigin ?? edge) + event.translation.width / unit
          seek(
            settings.trim(
              side, to: value, minimumGap: min(duration, max(0.05, 14 / unit)), duration: duration))
        }.onEnded { _ in
          trimOrigin = nil
          editing(false)
        }
      )
      .accessibilityElement()
      .accessibilityLabel(leading ? L("Start") : L("End"))
      .accessibilityValue(movieTime(edge))
      .accessibilityAdjustableAction { direction in
        seek(
          settings.trim(
            side, to: edge + (direction == .increment ? 0.1 : -0.1),
            minimumGap: 0.1, duration: duration))
      }
      .offset(x: edge * unit - 9, y: 25)
  }

  private func dragZoom(_ event: DragGesture.Value, cue: ZoomCue, width: CGFloat, unit: CGFloat) {
    if drag == nil {
      drag = cue
      editing(true)
      if width >= 54 {
        let local = event.startLocation.x - cue.start * unit
        dragEdge = local < 13 ? .start : local > width - 13 ? .end : nil
      }
    }
    guard let drag else { return }
    let delta = event.translation.width / unit
    let updated: ZoomCue?
    if let dragEdge {
      updated = settings.dragZoomEdge(dragEdge, of: drag, offset: delta, duration: duration)
    } else {
      updated = settings.moveZoom(drag, offset: delta, duration: duration)
    }
    if let updated { choose(updated) }
  }

  private func zoomBlock(_ cue: ZoomCue, index: Int, unit: CGFloat) -> some View {
    let width = max(2, (cue.end - cue.start) * unit)
    let on = selected == cue.id
    return RoundedRectangle(cornerRadius: 7)
      .fill(Color.accentColor.opacity(on ? 0.85 : 0.22))
      .overlay {
        if width >= 54 {
          HStack(spacing: 0) {
            Capsule().frame(width: 2, height: 13).opacity(0.6).frame(width: 13)
            HStack(spacing: 4) {
              if width > 150 { Image(systemName: "plus.magnifyingglass") }
              if width > 126 { Text(L("Zoom")) }
              Text(verbatim: String(format: "%02d", index + 1))
              if width >= 94 { Text(verbatim: "· " + zoomValue(cue.amount)) }
            }.font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
              .frame(maxWidth: .infinity)
            Capsule().frame(width: 2, height: 13).opacity(0.6).frame(width: 13)
          }.foregroundStyle(on ? .white : .primary)
        } else if width > 22 {
          Text(verbatim: "\(index + 1)").font(.caption)
        }
      }
      .overlay(
        RoundedRectangle(cornerRadius: 7).strokeBorder(Color.accentColor.opacity(on ? 1 : 0.35))
      )
      .frame(width: width, height: 32)
      .contentShape(Rectangle())
      .accessibilityElement().accessibilityAddTraits(.isButton)
      .accessibilityLabel(L("Zoom") + " " + movieTime(cue.start))
      .accessibilityAction { choose(cue) }
      .onTapGesture { choose(cue) }
      .gesture(
        DragGesture(minimumDistance: 3, coordinateSpace: .named("movie")).onChanged { event in
          dragZoom(event, cue: cue, width: width, unit: unit)
        }.onEnded { _ in
          drag = nil
          dragEdge = nil
          editing(false)
        }
      )
      .offset(x: cue.start * unit, y: 87)
  }

  private func trackLabel(_ title: String, _ symbol: String, _ tool: StudioTool, height: CGFloat)
    -> some View
  {
    Button {
      selectTool(tool)
    } label: {
      Label(title, systemImage: symbol).lineLimit(1).font(.callout.weight(.medium))
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
    }.buttonStyle(.plain).help(title)
  }

  private func cameraKey(_ t: Double, width: CGFloat) -> some View {
    let label = L("Camera") + " " + movieTime(t)
    let x: CGFloat = width * CGFloat(t / duration)
    let color: Color = abs(position - t) < 0.001 ? .accentColor : .white
    return Button {
      selectTool(.camera)
      seek(t)
    } label: {
      Image(systemName: "diamond.fill")
        .foregroundStyle(color)
        .shadow(color: .black, radius: 2)
        .frame(width: 16, height: 16).background(Color.black.opacity(0.5), in: Circle())
    }.buttonStyle(.plain).accessibilityLabel(label).help(label)
      .offset(x: x - 8, y: 56)
  }

  private var tracks: some View {
    GeometryReader { geo in
      let width = geo.size.width
      let unit = width / duration
      let interval = timelineInterval(duration: duration, width: width)
      let ticks = Int(duration / interval)
      ZStack(alignment: .topLeading) {
        ForEach(0...ticks, id: \.self) { i in
          let x = interval * Double(i) * unit
          Text(verbatim: movieTime(interval * Double(i))).font(
            .caption2.monospacedDigit()
          )
          .foregroundStyle(.secondary).frame(
            width: 62, alignment: i == 0 ? .leading : x > width - 31 ? .trailing : .center
          )
          .offset(x: min(width - 62, max(0, x - 31)))
          Rectangle().fill(.tertiary).frame(width: 1, height: 6).offset(x: x, y: 16)
        }
        HStack(spacing: 0) {
          ForEach(frames.indices, id: \.self) { i in
            Image(nsImage: frames[i]).resizable().scaledToFill()
              .frame(width: width / CGFloat(frames.count), height: 54).clipped()
          }
        }.frame(width: width, height: 54).background(.quaternary).clipShape(
          RoundedRectangle(cornerRadius: 7)
        ).offset(y: 25)
        Rectangle().fill(.black.opacity(0.62)).frame(
          width: max(0, settings.start * unit), height: 54
        ).offset(y: 25)
        Rectangle().fill(.black.opacity(0.62)).frame(
          width: max(0, (duration - settings.end) * unit), height: 54
        ).offset(x: settings.end * unit, y: 25)
        RoundedRectangle(cornerRadius: 5).strokeBorder(Color.accentColor, lineWidth: 2)
          .frame(width: (settings.end - settings.start) * unit, height: 54).offset(
            x: settings.start * unit, y: 25)
        Color.clear.frame(height: 80).contentShape(Rectangle())
          .gesture(
            DragGesture(minimumDistance: 0).onChanged {
              seek(min(duration, max(0, $0.location.x / unit)))
            })
        trimHandle(true, unit: unit)
        trimHandle(false, unit: unit)
        if let clip = settings.overlay {
          ForEach(clip.frames, id: \.time) { key in
            cameraKey(clip.start + key.time, width: width)
          }
        }
        RoundedRectangle(cornerRadius: 7).fill(.quaternary).frame(height: 32)
          .overlay {
            if settings.cues.isEmpty {
              Text(L("Click this track to add a zoom")).foregroundStyle(.secondary).font(.caption)
            }
          }.contentShape(Rectangle()).onTapGesture { add($0.x / unit) }.offset(y: 87)
        ForEach(Array(settings.orderedCues.enumerated()), id: \.element.id) { i, cue in
          zoomBlock(cue, index: i, unit: unit)
        }
        if !clicks.isEmpty {
          RoundedRectangle(cornerRadius: 7).fill(Color.purple.opacity(0.1)).frame(height: 30)
            .overlay(Rectangle().fill(Color.purple.opacity(0.3)).frame(height: 1)).offset(y: 127)
          ForEach(Array(clicks.enumerated()), id: \.offset) { _, click in
            Button {
              selectTool(.clicks)
              seek(click.time)
            } label: {
              Image(systemName: "cursorarrow.click").font(.caption.weight(.semibold))
                .foregroundStyle(Color(nsColor: .systemPurple)).frame(width: 23, height: 23)
                .background(.regularMaterial, in: Circle()).overlay(
                  Circle().stroke(Color.purple.opacity(0.7)))
            }.buttonStyle(.plain).accessibilityLabel(movieTime(click.time)).help(
              movieTime(click.time)
            )
            .offset(x: click.time * unit - 11.5, y: 130)
          }
        }
        Rectangle().fill(Color(nsColor: .systemRed)).frame(width: 1.5, height: height - 15)
          .overlay(alignment: .top) {
            Circle().fill(Color(nsColor: .systemRed)).frame(width: 8, height: 8)
          }
          .offset(x: position * unit, y: 15).allowsHitTesting(false)
      }.coordinateSpace(name: "movie")
    }
  }

  var body: some View {
    VStack(spacing: 10) {
      HStack(spacing: 12) {
        Text(L("Timeline")).font(.headline)
        Text(verbatim: movieTime((settings.end - settings.start) / settings.speed))
          .monospacedDigit().foregroundStyle(.secondary)
        Spacer()
        Button {
          selectTool(.trim)
        } label: {
          Label(L("Trim"), systemImage: "scissors")
        }
        Button {
          add(position)
        } label: {
          Label(L("Add zoom"), systemImage: "plus")
        }
      }
      Divider()
      HStack(spacing: 18) {
        VStack(spacing: 8) {
          trackLabel(L("Video"), "film", .trim, height: 54)
          trackLabel(L("Zoom"), "plus.magnifyingglass", .zoom, height: 32)
          if !clicks.isEmpty { trackLabel(L("Clicks"), "cursorarrow.click", .clicks, height: 30) }
        }.padding(.top, 25).frame(width: 106, height: height, alignment: .topLeading)
        tracks
      }.frame(height: height)
    }.padding(.horizontal, 22).padding(.vertical, 12).background(.bar)
  }
}
