import SwiftUI

/// Defaults seed each new recording. Changes made in the selector stay with that take.
@Observable final class RecordingTiming {
  static let stopKey = "recordingStopAfterDefault"
  static let limits = [5, 10, 15, 30, 60, 120, 300]
  var stopAfter: Int
  var countdown: Int
  private var lastDelay: Int

  init(_ defaults: UserDefaults = .standard) {
    let limit = defaults.integer(forKey: Self.stopKey)
    stopAfter = Self.limits.contains(limit) ? limit : 0
    let timer = CaptureTimer(defaults)
    let delay = timer.enabled ? timer.seconds : min(10, max(0, defaults.integer(forKey: "recordCountdown")))
    countdown = delay
    lastDelay = delay > 0 ? delay : timer.seconds
  }

  func toggle() {
    if countdown > 0 {
      lastDelay = countdown
      countdown = 0
    } else {
      countdown = lastDelay
    }
  }
}

enum RecordingMode {
  case video, gif, studio
  static func shortcut(_ modifiers: NSEvent.ModifierFlags, studio: Bool, insertion: Bool = false) -> Self {
    if insertion { return .video }
    if modifiers.contains(.option) { return .gif }
    return studio != modifiers.contains(.shift) ? .studio : .video
  }
}

struct RecordingOptions: View {
  @State var width: String
  @State var height: String
  let limit: CGSize
  var insertion = false
  var availableWidth: CGFloat = 440
  var camera: Binding<Bool> = .constant(false)
  var microphoneChanged: (Bool) -> Void = { _ in }
  @Bindable var timing = RecordingTiming()
  var isolated = false
  var fullDisplay = false
  let apply: (CGSize, RecordingMode?) -> Void
  @AppStorage("mic") private var mic = false
  @AppStorage("clicks") private var clicks = true
  @AppStorage("recordAudio") private var audio = false
  @AppStorage("recordCursor") private var cursor = true
  @AppStorage("editablePointer") private var editablePointer = false
  @AppStorage("studioMode") private var studio = false

  static func validArea(_ string: String, screens: [CGRect]) -> CGRect? {
    let area = NSRectFromString(string)
    guard area.width >= 4, area.height >= 4, screens.contains(where: { $0.contains(area) }) else {
      return nil
    }
    return area
  }
  private func submit(_ mode: RecordingMode? = nil) {
    guard let w = Double(width.replacingOccurrences(of: ",", with: ".")),
      let h = Double(height.replacingOccurrences(of: ",", with: ".")),
      w >= 4, h >= 4, w <= limit.width, h <= limit.height
    else {
      NSSound.beep()
      return
    }
    apply(CGSize(width: w, height: h), mode)
  }
  private var compact: Bool { availableWidth < 408 }
  var body: some View {
    VStack(spacing: 9) {
      frameControls
      HStack(spacing: 7) {
        if insertion {
          Button {
            submit(.video)
          } label: {
            HStack {
              Image(systemName: "record.circle")
              Text(L("Insert recording"))
              Spacer()
              FloatingShortcut(key: "↩")
            }.padding(.horizontal, 14).frame(height: 42)
          }.floatingButton(.primary, radius: 12)
        } else {
          modeButton(
            .video, "film", L("Video"), camera.wrappedValue ? L("Merged camera") : L("No auto zoom"),
            L("Record Video"))
          modeButton(.gif, "repeat", "GIF", L("Silent loop"), L("Record GIF"))
          modeButton(
            .studio, "timeline.selection", L("Video Editor"),
            camera.wrappedValue ? L("Editable camera") : L("Click zooms"),
            L("Record with click zooms")
          )
          .help(L("Click zooms are editable. Saved projects include click positions and times."))
        }
      }
      sources
    }
    .padding(11).frame(width: max(0, min(408, availableWidth - 16)))
    .floatingPanel()
    .shadow(color: .black.opacity(0.24), radius: 5, y: 2)
    .padding(8)
  }

  private var frameControls: some View {
    HStack(spacing: compact ? 2 : 4) {
      FloatingIconButton(symbol: "display", title: L("Fullscreen")) { apply(limit, nil) }
      HStack(spacing: 1) {
        dimension(L("Width"), $width)
        Text("×").foregroundStyle(.secondary).fixedSize()
        dimension(L("Height"), $height)
        if !compact {
          Text(verbatim: "pt").fixedSize().font(.caption).foregroundStyle(.secondary).padding(.trailing, 7)
        }
      }
      FloatingIconButton(symbol: "checkmark", title: L("Apply"), emphasis: .secondary) { submit() }
      Spacer(minLength: 0)
      timerButton
      options
      FloatingIconButton(symbol: "xmark", title: L("Cancel")) { apply(.zero, nil) }
    }.frame(height: 28)
  }

  var timerButton: some View {
    let on = timing.countdown > 0
    return Button {
      timing.toggle()
    } label: {
      HStack(spacing: 3) {
        if !compact || !on { Image(systemName: "timer") }
        if on {
          Text(verbatim: "\(timing.countdown)s").monospacedDigit()
          Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
        } else if !compact {
          Text(L("Off"))
        }
      }.font(.system(size: 12, weight: .medium))
        .lineLimit(1).minimumScaleFactor(0.85)
        .padding(.horizontal, compact ? 0 : 6)
        .frame(minWidth: compact ? 41 : 69)
        .frame(height: 27)
    }.floatingButton(on ? .selected : .secondary).help(on ? L("Turn off Self-Timer") : L("Self-Timer"))
      .accessibilityLabel(on ? L("Turn off Self-Timer") : L("Self-Timer"))
      .accessibilityValue(on ? L("%ld seconds", timing.countdown) : L("Off"))
  }

  private var options: some View {
    FloatingMenu(title: L("Options"), width: timing.stopAfter > 0 ? 55 : 28) {
      HStack(spacing: 4) {
        if timing.stopAfter > 0 {
          Image(systemName: "stop.circle")
          Text(verbatim: "\(timing.stopAfter)s").monospacedDigit()
        } else {
          Image(systemName: "slider.horizontal.3")
        }
      }.font(.system(size: 12, weight: .medium)).lineLimit(1)
    } items: {
      Picker(L("Self-Timer"), selection: $timing.countdown) {
        Text(L("Off")).tag(0)
        ForEach([3, 5, 10], id: \.self) { Text(L("%ld seconds", $0)).tag($0) }
        if ![0, 3, 5, 10].contains(timing.countdown) {
          Text(L("%ld seconds", timing.countdown)).tag(timing.countdown)
        }
      }
      Picker(L("Stop after"), selection: $timing.stopAfter) {
        Text(L("Stop manually")).tag(0)
        ForEach(RecordingTiming.limits, id: \.self) {
          Text(L("%ld seconds", $0)).tag($0)
        }
      }
      if !insertion { Toggle(L("Click zooms"), isOn: $studio) }
      if #available(macOS 15, *), !insertion, !isolated {
        Toggle(L("Editable pointer · click zooms"), isOn: $editablePointer).disabled(!cursor)
      }
    }.guide(.settings)
  }

  private var sources: some View {
    HStack(spacing: 5) {
      control(
        camera.wrappedValue && !isolated ? "video.fill" : "video.slash.fill",
        L("Camera overlay"), isolated ? .constant(false) : camera
      ).disabled(isolated)
      control(
        mic ? "mic.fill" : "mic.slash.fill", L("Record microphone"),
        Binding(
          get: { mic },
          set: {
            mic = $0; microphoneChanged($0)
          })
      ).guide(.mic)
      if #available(macOS 15, *) {
        control(audio ? "speaker.wave.2.fill" : "speaker.slash.fill", L("Record computer audio"), $audio)
      }
      Spacer(minLength: 0)
      Text(isolated ? L("Window") : (fullDisplay ? L("Fullscreen") : L("Area")))
        .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.76))
        .lineLimit(1).minimumScaleFactor(0.8)
      Spacer(minLength: 0)
      if #available(macOS 15, *) {
        control("cursorarrow", L("Show pointer"), $cursor)
      }
      control("cursorarrow.click.2", L("Show mouse clicks"), $clicks)
    }
  }

  private func dimension(_ name: String, _ value: Binding<String>) -> some View {
    FloatingDimension(title: name, value: value, width: compact ? 39 : 49)
      .onSubmit { submit() }
  }

  private func control(_ symbol: String, _ title: String, _ value: Binding<Bool>) -> some View {
    FloatingIconButton(
      symbol: symbol, title: title, emphasis: value.wrappedValue ? .selected : .secondary,
      width: compact ? 38 : 45
    ) { value.wrappedValue.toggle() }
    .accessibilityAddTraits(value.wrappedValue ? .isSelected : [])
  }

  private func modeButton(
    _ mode: RecordingMode, _ symbol: String, _ title: String, _ detail: String, _ action: String
  ) -> some View {
    let primary = RecordingMode.shortcut([], studio: studio) == mode
    let shortcut = mode == .gif ? "⌥↩" : (primary ? "↩" : "⇧↩")
    return Button {
      submit(mode)
    } label: {
      VStack(alignment: .leading, spacing: 2) {
        HStack {
          Image(systemName: symbol).font(.system(size: 17, weight: .medium))
            .foregroundStyle(primary ? Color.white : (mode == .gif ? .mint : .cyan))
          Spacer(minLength: 1)
          FloatingShortcut(key: shortcut)
        }.frame(height: 20).padding(.bottom, 6)
        Text(title).font(.system(size: compact ? 12 : 14, weight: .semibold))
        Text(detail).font(.system(size: compact ? 10 : 11, weight: .medium))
          .foregroundStyle(.white.opacity(primary ? 1 : 0.85))
      }
      .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, compact ? 7 : 11).padding(.vertical, 10)
    }
    .floatingButton(primary ? .primary : .secondary, radius: 12)
    .help(action).accessibilityLabel(action + ", " + detail)
    .accessibilityHint(Text(verbatim: shortcut))
  }
}
