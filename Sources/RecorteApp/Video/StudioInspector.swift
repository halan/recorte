import SwiftUI
import VideoStudio

enum StudioTool: CaseIterable {
  case camera, zoom, trim, clicks, background, output
  var label: String {
    switch self {
    case .zoom: L("Zoom")
    case .camera: L("Camera")
    case .trim: L("Trim")
    case .clicks: L("Clicks")
    case .background: L("Background")
    case .output: L("Output")
    }
  }
  var icon: String {
    switch self {
    case .zoom: "plus.magnifyingglass"
    case .camera: "video"
    case .trim: "timeline.selection"
    case .clicks: "cursorarrow.click"
    case .background: "photo"
    case .output: "slider.horizontal.3"
    }
  }
}

func zoomValue(_ value: Double) -> String {
  value.formatted(.number.precision(.fractionLength(0...2))) + "×"
}

struct StudioInspector: View {
  @Binding var settings: RenderSettings
  @Binding var framing: Bool
  let tool: StudioTool
  let cue: ZoomCue?
  let duration: Double
  let position: Double
  let seek: (Double) -> Void
  let choose: (ZoomCue) -> Void
  let editing: (Bool) -> Void
  let export: () -> Void
  let exporting: Bool

  private func slider(
    _ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
    _ step: Double, _ display: String
  ) -> some View {
    VStack(spacing: 6) {
      HStack {
        Text(label)
        Spacer()
        Text(verbatim: display).monospacedDigit()
          .frame(minWidth: 52).padding(.horizontal, 6).padding(.vertical, 3)
          .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
      }
      Slider(value: value, in: range, step: step, onEditingChanged: editing).accessibilityLabel(
        label)
    }
  }

  @ViewBuilder private var camera: some View {
    if let clip = settings.overlay {
      let t = position - clip.start
      let point = clip.point(at: t)
      let keys = clip.frames
      let i = clip.track.index(at: t)
      let canMove = clip.canMove(at: t)
      let previous = keys.last { $0.time < t - 0.001 }
      let next = keys.first { $0.time > t + 0.001 }
      VStack(alignment: .leading, spacing: 9) {
        HStack {
          Text(L("Position")).font(.headline)
          Spacer()
          Text(verbatim: movieTime(position)).monospacedDigit().foregroundStyle(.secondary)
        }
        HStack {
          Button {
            if let previous { seek(clip.start + previous.time) }
          } label: {
            Image(systemName: "backward.end.fill")
          }.disabled(previous == nil).accessibilityLabel(L("Previous keyframe"))
          Button {
            if i == nil {
              settings.overlay?.move(to: point, at: t)
            } else {
              settings.overlay?.position?.remove(at: t)
            }
          } label: {
            Label(
              i == nil ? L("Add keyframe") : L("Remove keyframe"),
              systemImage: i == nil ? "diamond" : "diamond.fill"
            )
            .frame(maxWidth: .infinity).lineLimit(1).minimumScaleFactor(0.75)
          }.disabled(!canMove)
          Button {
            if let next { seek(clip.start + next.time) }
          } label: {
            Image(systemName: "forward.end.fill")
          }.disabled(next == nil).accessibilityLabel(L("Next keyframe"))
        }
        if !keys.isEmpty {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack {
              ForEach(keys, id: \.time) { key in
                Button {
                  seek(clip.start + key.time)
                } label: {
                  Text(verbatim: movieTime(clip.start + key.time)).monospacedDigit()
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(
                      abs(t - key.time) < 0.001 ? Color.accentColor : Color.white.opacity(0.09),
                      in: Capsule())
                }.buttonStyle(.plain)
              }
            }
          }
        }
        Text(L("To next keyframe")).foregroundStyle(.secondary)
        let active = keys.last { $0.time <= t + 0.0001 }
        Picker(
          L("To next keyframe"),
          selection: Binding(
            get: { active?.motion ?? .linear },
            set: { motion in
              if let active { settings.overlay?.move(to: active.value, at: active.time, motion: motion) }
            })
        ) {
          Text(L("Hold")).tag(Interpolation.hold)
          Text(L("Linear")).tag(Interpolation.linear)
          Text(L("Smooth")).tag(Interpolation.smooth)
        }.labelsHidden().pickerStyle(.segmented).disabled(active == nil)
        ForEach([true, false], id: \.self) { horizontal in
          let value = horizontal ? point.x : point.y
          slider(
            horizontal ? L("Horizontal") : L("Vertical"),
            Binding(
              get: { value },
              set: { new in
                settings.overlay?.move(
                  to: horizontal ? CGPoint(x: new, y: point.y) : CGPoint(x: point.x, y: new), at: t)
              }), 0...1, 0.01, "\(Int((value * 100).rounded()))%"
          ).disabled(!canMove)
        }
      }
      Divider()
      cameraSlider(L("Size"), \.size, 0.24, 0.08...0.75)
      cameraSlider(L("Mask rounding"), \.rounding, 1, 0...1)
      cameraSlider(L("Shadow"), \.shade, 0.35, 0...1)
    }
  }

  private func cameraSlider(
    _ label: String, _ path: WritableKeyPath<VideoOverlay, Double?>,
    _ initial: Double, _ range: ClosedRange<Double>
  ) -> some View {
    let value = settings.overlay?[keyPath: path] ?? initial
    return slider(
      label, Binding(get: { value }, set: { settings.overlay?[keyPath: path] = $0 }),
      range, 0.01, "\(Int((value * 100).rounded()))%")
  }

  @ViewBuilder private var zoom: some View {
    if let cue {
      Picker(L("Zoom"), selection: $framing) {
        Text(L("Adjust focus")).tag(true)
        Text(L("Preview")).tag(false)
      }.labelsHidden().pickerStyle(.segmented)
      slider(
        L("Magnification"),
        Binding(get: { cue.amount }, set: { settings.setZoomAmount(cue.id, amount: $0) }),
        1.1...4, 0.1, zoomValue(cue.amount))
      let maximum = settings.maximumLength(for: cue, duration: duration)
      slider(
        L("Duration"),
        Binding(
          get: { cue.end - cue.start },
          set: { length in
            if let updated = settings.resizeZoom(cue.id, length: length, duration: duration) {
              seek((updated.start + updated.end) / 2)
            }
          }), 0.15...max(0.16, maximum), 0.01, L("%.2f s", cue.end - cue.start))
      Divider()
      VStack(alignment: .leading, spacing: 8) {
        Text(L("Transition"))
        Picker(
          L("Transition"),
          selection: Binding(
            get: { cue.transition ?? .smooth },
            set: {
              settings.setTransition(cue.id, $0)
            })
        ) {
          Text(L("Smooth")).tag(ZoomCue.Transition.smooth)
          Text(L("Linear")).tag(ZoomCue.Transition.linear)
          Text(L("Quick")).tag(ZoomCue.Transition.quick)
        }.labelsHidden().pickerStyle(.segmented)
      }
      Button {
        settings.centerFocus(cue.id, on: CGPoint(x: 0.5, y: 0.5))
        framing = true
      } label: {
        Label(L("Center focus"), systemImage: "scope").frame(maxWidth: .infinity)
      }
      Text(L("Drag the focus area in the preview.")).font(.callout).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    } else {
      Text(L("Add a zoom to the timeline, then click the preview to set its focus."))
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      ForEach(settings.orderedCues) { item in
        Button {
          choose(item)
        } label: {
          HStack {
            Image(systemName: "plus.magnifyingglass")
            Text(verbatim: movieTime(item.start))
            Spacer()
            Text(verbatim: zoomValue(item.amount))
          }.monospacedDigit()
        }
      }
    }
  }

  private func trim(_ edge: RenderSettings.TrimEdge, to time: Double) {
    seek(settings.trim(edge, to: time, minimumGap: 0.05, duration: duration))
  }

  @ViewBuilder private var clip: some View {
    slider(
      L("Start"), Binding(get: { settings.start }, set: { trim(.start, to: $0) }),
      0...max(0.01, settings.end), 0.01, movieTime(settings.start))
    slider(
      L("End"), Binding(get: { settings.end }, set: { trim(.end, to: $0) }),
      settings.start...max(settings.start + 0.01, duration), 0.01, movieTime(settings.end))
    HStack {
      Button(L("Set start")) { trim(.start, to: position) }
      Spacer()
      Button(L("Set end")) { trim(.end, to: position) }
    }
    Button(L("Reset trim")) {
      trim(.end, to: duration)
      trim(.start, to: 0)
    }
    Divider()
    Picker(L("Center zoom"), selection: $settings.zoom) {
      ForEach([1.0, 1.25, 1.5, 2], id: \.self) { Text(verbatim: zoomValue($0)).tag($0) }
    }
    Toggle(L("Mute"), isOn: $settings.mute).disabled(settings.gif)
  }

  @ViewBuilder private var clicks: some View {
    if let track = settings.pointer {
      Toggle(
        L("Show pointer"), isOn: Binding(get: { track.visible }, set: { settings.pointer?.visible = $0 }))
      if track.visible {
        Toggle(
          L("Smooth movement"), isOn: Binding(get: { track.smooth }, set: { settings.pointer?.smooth = $0 }))
        Toggle(
          L("Freeze last 0.6 s"), isOn: Binding(get: { track.freeze }, set: { settings.pointer?.freeze = $0 })
        )
        slider(
          L("Size"), Binding(get: { Double(track.size) }, set: { settings.pointer?.size = Int($0) }),
          18...120, 2, "\(track.size) px")
      }
      Divider()
    }
    if let samples = settings.clicks, !samples.isEmpty {
      Toggle(
        L("Highlight clicks"),
        isOn: Binding(
          get: { settings.highlightClicks == true }, set: { settings.highlightClicks = $0 }))
      if settings.highlightClicks == true {
        slider(
          L("Size"),
          Binding(get: { Double(settings.clickSize ?? 48) }, set: { settings.clickSize = Int($0) }),
          12...120, 2, "\(settings.clickSize ?? 48) px")
      }
      if settings.pointer == nil {
        Text(L("The recorded pointer is part of the video.")).font(.callout).foregroundStyle(.secondary)
      }
      Divider()
      ForEach(Array(samples.enumerated()), id: \.offset) { i, sample in
        Button {
          seek(sample.time)
        } label: {
          HStack {
            Image(systemName: "cursorarrow.click")
            Text(verbatim: "#\(i+1)")
            Spacer()
            Text(verbatim: movieTime(sample.time)).monospacedDigit()
          }
        }
      }
    } else if settings.pointer == nil {
      Text(L("Record with click zooms to see click markers here."))
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder private var background: some View {
    Toggle(L("Background"), isOn: $settings.background)
    if settings.background {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 33))], spacing: 10) {
        ForEach(RenderSettings.colors, id: \.self) { color in
          Button {
            settings.color = color
          } label: {
            Circle().fill(movieSwatch(color)).frame(width: 28, height: 28)
              .overlay(Circle().stroke(.white.opacity(0.25)))
              .overlay(
                Circle().stroke(Color.accentColor, lineWidth: 2).padding(-3).opacity(
                  settings.color == color ? 1 : 0))
          }.buttonStyle(.plain).accessibilityLabel("#" + color)
        }
      }
      slider(
        L("Padding"),
        Binding(get: { Double(settings.padding) }, set: { settings.padding = Int($0) }),
        0...160, 2, "\(settings.padding) px")
      slider(
        L("Corners"),
        Binding(
          get: { Double(settings.cornerRadius ?? 0) }, set: { settings.cornerRadius = Int($0) }),
        0...48, 1, "\(settings.cornerRadius ?? 0) px")
      Toggle(
        L("Shadow"), isOn: Binding(get: { settings.shadow == true }, set: { settings.shadow = $0 }))
    }
  }

  @ViewBuilder private var output: some View {
    Picker(L("Export"), selection: $settings.gif) {
      Text(verbatim: "MP4").tag(false)
      Text(verbatim: "GIF").tag(true)
    }.labelsHidden().pickerStyle(.segmented)
    Picker(L("Width"), selection: $settings.width) {
      Text(L("Original")).tag(0)
      ForEach([640, 960, 1280, 1920], id: \.self) { Text(verbatim: "\($0) px").tag($0) }
    }
    if settings.gif {
      Picker(L("Frame rate"), selection: $settings.fps) {
        ForEach([10, 15, 24], id: \.self) { Text(verbatim: "\($0) fps").tag($0) }
      }
    } else {
      Picker(
        L("Frame rate"),
        selection: Binding(get: { settings.videoFPS ?? 0 }, set: { settings.videoFPS = $0 })
      ) {
        Text(L("Original")).tag(0)
        ForEach([24, 30, 60], id: \.self) { Text(verbatim: "\($0) fps").tag($0) }
      }
      Toggle(L("Mute"), isOn: $settings.mute)
    }
    Divider()
    LabeledContent(
      L("Duration"), value: movieTime((settings.end - settings.start) / settings.speed))
    Button(action: export) {
      Label(L("Export…"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
    }.buttonStyle(.borderedProminent).disabled(exporting)
  }

  var body: some View {
    GeometryReader { geo in
      let compact = geo.size.height < 425
      ScrollView {
        VStack(alignment: .leading, spacing: compact ? 7 : 16) {
          HStack {
            Label(tool.label, systemImage: tool.icon).font(.headline)
            if tool == .zoom, let cue {
              if let i = settings.orderedCues.firstIndex(of: cue) {
                Text(verbatim: String(format: "%02d", i + 1)).foregroundStyle(.secondary)
              }
              Spacer()
              Button {
                settings.removeZoom(cue.id)
              } label: {
                Image(systemName: "trash")
              }.buttonStyle(.borderless).help(L("Remove zoom")).accessibilityLabel(L("Remove zoom"))
            }
          }
          Divider()
          switch tool {
          case .zoom: zoom
          case .camera: camera
          case .trim: clip
          case .clicks: clicks
          case .background: background
          case .output: output
          }
        }.padding(.vertical, compact ? 9 : 18).padding(.horizontal, 18).frame(
          maxWidth: .infinity, alignment: .leading)
      }
    }.frame(width: 276).background(.bar).toggleStyle(.switch)
  }
}
