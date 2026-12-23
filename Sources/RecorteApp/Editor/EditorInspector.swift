import ImageEditing
import SwiftUI

struct EditorInspector: View {
  @ObservedObject var state: EditorState
  @AppStorage("showColorNames") private var showColorNames = false
  @AppStorage("arrowShadow") private var defaultShadow = true
  @AppStorage("doubleEndedArrow") private var doubleDefault = false
  @AppStorage("objectSnap") private var snap = true
  @AppStorage("invertArrows") private var reverseArrows = false
  private var tool: AnnotationTool { state.activeTool }
  private var arrow: Mark? { state.inspectingArrow ? state.inspected : nil }
  private var swatches: [(Color, String)] {
    [
      (.red, L("Red")), (.orange, L("Orange")), (.yellow, L("Yellow")), (.green, L("Green")),
      (.blue, L("Blue")), (.purple, L("Purple")), (.black, L("Black")), (.white, L("White")),
    ]
  }

  var body: some View {
    if let model = state.scrollEdit {
      ScrollInspector(model: model)
    } else {
      annotationInspector
    }
  }

  private var annotationInspector: some View {
    VStack(spacing: 16) {
      Picker(L("Properties"), selection: $state.objects) {
        Text(L("Properties")).tag(false)
        Text(L("Objects")).tag(true)
      }.labelsHidden().pickerStyle(.segmented).guide(.objects)
      if !state.showingMasks {
        Toggle(L("Snap objects (G)"), isOn: $snap).toggleStyle(.switch).controlSize(.small)
          .guide(.snapObjects)
      }
      EditorSidebarScroll {
        VStack(alignment: .leading, spacing: 18) {
          if let canvas = state.canvas, canvas.scrollMetadata != nil {
            Button {
              state.editor?.editScroll()
            } label: {
              Label(L("Adjust joins"), systemImage: "rectangle.split.1x2")
                .frame(maxWidth: .infinity)
            }.disabled(!canvas.canAdjustJoins)
            if !canvas.canAdjustJoins {
              Text(
                canvas.marks.isEmpty
                  ? L("Review sensitive regions before adjusting joins.")
                  : L("Undo annotations to adjust joins.")
              )
              .font(.caption).foregroundStyle(.secondary)
            }
          }
          if state.objects {
            objects
          } else if state.showingMasks {
            MaskProperties(state: state)
          } else {
            properties
          }
        }.padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
      }
      if state.inspected != nil || state.masks.count > 0 {
        Divider()
        Button(role: .destructive) {
          state.removeSelection()
        } label: {
          Label(L("Remove annotation"), systemImage: "trash").foregroundStyle(.red)
        }.buttonStyle(.plain)
      }
    }.padding(17).disabled(state.comparing)
      .background(Color(nsColor: .windowBackgroundColor))
      .overlay(alignment: .leading) { Rectangle().fill(.separator).frame(width: 1) }
  }

  @ViewBuilder private var objects: some View {
    if let canvas = state.canvas {
      let indices = canvas.marks.indices.reversed().sorted {
        priority(canvas.marks[$0]) > priority(canvas.marks[$1])
      }
      ForEach(indices, id: \.self) { index in
        let mark = canvas.marks[index]
        let active = canvas.selected == index || canvas.selectedMasks.contains(index)
        Button {
          state.selectObject(index)
        } label: {
          HStack {
            objectIcon(mark).frame(width: 22).accessibilityHidden(true)
            Text(mark.areaCopy == nil ? mark.tool.presentation.title : L("Copy area"))
            if mark.tool.group == .rectangle && mark.fill.style != .outline {
              Text(mark.fill.style.title).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(verbatim: "\(index + 1)").foregroundStyle(.secondary)
          }.padding(10).background(
            active ? Color.accentColor.opacity(0.17) : .clear,
            in: RoundedRectangle(cornerRadius: 8)
          ).contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
      Divider()
      Label(L("Original"), systemImage: "lock").foregroundStyle(.secondary)
    }
  }

  @ViewBuilder private func objectIcon(_ mark: Mark) -> some View {
    let fill = mark.tool.group == .rectangle ? mark.fill.style : .outline
    switch (mark.tool, fill) {
    case (.blackout, _): MaskEffectIcon(effect: .blackout, size: 12)
    case (.pixelate, _), (_, .pixelate): MaskEffectIcon(effect: .pixelate, size: 12)
    case (_, .solid): Image(systemName: mark.tool.presentation.symbol + ".fill")
    case (_, .blur): Image(systemName: "drop.fill")
    default: Image(systemName: mark.tool.presentation.symbol)
    }
  }

  private func priority(_ mark: Mark) -> Int {
    mark.tool == .blackout ? 2 : mark.tool.isMask ? 1 : 0
  }

  @ViewBuilder private var properties: some View {
    HStack {
      if tool.group == .rectangle {
        Label(L("Shapes"), systemImage: "square.on.circle").font(.title3.bold())
      } else {
        let title =
          state.inspected?.areaCopy == nil ? tool.presentation : AnnotationTool.copyArea.presentation
        Label(title.title, systemImage: title.symbol).font(.title3.bold())
      }
      Spacer()
      if !tool.presentation.shortcut.isEmpty {
        Text(verbatim: tool.presentation.shortcut.uppercased()).font(.caption)
          .foregroundStyle(.secondary).padding(5).background(
            .quaternary, in: RoundedRectangle(cornerRadius: 5))
      }
    }
    Divider()
    if tool == .copyArea || state.inspected?.areaCopy != nil {
      AreaProperties(state: state)
    } else if tool == .select || tool == .image || tool == .crop {
      if tool == .image { ImageProperties(state: state) }
      Button(L("Add background (B)")) { state.editor?.backgroundTool() }
      if tool != .image { Button(L("Resize…")) { state.editor?.performMore(.resize) } }
    } else {
      if tool.group == .rectangle {
        shapePicker
        shapeFillControls
      } else {
        colors
        thickness
      }
      if tool == .arrow { arrowControls }
      if tool == .highlighter && state.inspected == nil { MarkerControls(state: state) }
      if (tool == .text || tool.group == .highlight) && state.inspected == nil {
        ForEach(tool.group.options, id: \.label) { option in
          Button(option.label) { state.editor?.applyStyle(option) }
        }
      }
    }
  }

  private var shapePicker: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack(spacing: 6) {
        ForEach(AnnotationTool.rectangle.options, id: \.tool) { option in
          let active = option.tool == tool
          let shortcut = option.tool.presentation.shortcut.uppercased()
          Button {
            state.chooseShape(option.tool)
          } label: {
            HStack(spacing: 7) {
              Image(systemName: option.tool.presentation.symbol).font(.title3)
              Text(verbatim: shortcut).font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity).frame(height: 36)
              .background(
                (active ? Color.accentColor : .secondary).opacity(0.09),
                in: RoundedRectangle(cornerRadius: 8)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 8).strokeBorder(
                  active ? Color.accentColor : Color.primary.opacity(0.12))
              )
              .contentShape(Rectangle())
          }.buttonStyle(.plain).help(option.label + " (" + shortcut + ")")
            .accessibilityLabel(option.label).accessibilityAddTraits(active ? .isSelected : [])
        }
      }
      Text(tool.presentation.title).font(.callout).foregroundStyle(.secondary)
    }
  }

  @ViewBuilder private var shapeFillControls: some View {
    let fill = state.shapeFill
    VStack(alignment: .leading, spacing: 6) {
      Text(L("Fill")).font(.callout.weight(.semibold))
      Picker(L("Fill"), selection: $state.shapeFill.style) {
        ForEach(ShapeFill.allCases, id: \.self) { style in
          Text(style.title).tag(style)
        }
      }.labelsHidden().controlSize(.large).frame(maxWidth: .infinity)
    }
    if fill.style.isFilter {
      let label = fill.style == .pixelate ? L("Block size") : L("Blur radius")
      adjustment(
        label, value: $state.shapeFill.level, range: ShapeAppearance.levels,
        display: "\(Int(fill.level)) px")
      Text(L("Opaque cover is best for sensitive data.")).font(.caption).foregroundStyle(.secondary)
    } else {
      colors
      if fill.style == .outline { thickness }
    }
  }

  private var colors: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(L("Color")).font(.callout.weight(.semibold))
        Spacer()
        Text(verbatim: hex(state.color)).font(.caption.monospaced()).foregroundStyle(.secondary)
        ColorPicker(L("Custom color"), selection: $state.color, supportsOpacity: false)
          .labelsHidden()
      }
      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: showColorNames ? 4 : 8),
        spacing: 6
      ) {
        ForEach(swatches, id: \.1) { color, name in
          Button {
            state.color = color
          } label: {
            VStack {
              Circle().fill(color).frame(width: 20, height: 20)
                .overlay(Circle().strokeBorder(.primary.opacity(0.14)))
                .overlay(
                  Circle().stroke(
                    hex(state.color) == hex(color) ? Color.primary : .clear, lineWidth: 1.4
                  ).padding(-3)
                )
                .padding(.vertical, 4)
              if showColorNames { Text(name).font(.caption2) }
            }
          }.buttonStyle(.plain).help(name).accessibilityLabel(name)
        }
      }
    }
  }

  private func hex(_ color: Color) -> String {
    guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return "" }
    return String(
      format: "#%02X%02X%02X", Int((rgb.redComponent * 255).rounded()),
      Int((rgb.greenComponent * 255).rounded()), Int((rgb.blueComponent * 255).rounded()))
  }

  private func adjustment(
    _ label: String, value: Binding<Double>, range: ClosedRange<Double>, display: String
  ) -> some View {
    VStack(spacing: 6) {
      HStack {
        Text(label).font(.callout.weight(.semibold))
        Spacer()
        Text(verbatim: display).monospacedDigit().font(.callout)
          .padding(.horizontal, 9).padding(.vertical, 4).background(
            .quaternary, in: RoundedRectangle(cornerRadius: 6))
      }
      Slider(value: value, in: range, onEditingChanged: state.sliderEditing).accessibilityLabel(
        label)
    }
  }
  private var thickness: some View {
    let width = state.thickness * (state.canvas?.baseStroke ?? 3) * 2
    return adjustment(
      L("Thickness"), value: $state.thickness, range: 0.4...3,
      display: tool == .arrow
        ? Double(width).formatted(.number.precision(.fractionLength(0...1))) + " pt"
        : state.thickness.formatted(.number.precision(.fractionLength(0...2))) + "×")
  }

  @ViewBuilder private var arrowControls: some View {
    Divider()
    VStack(alignment: .leading, spacing: 10) {
      Text(L("Arrow style")).font(.callout.weight(.semibold))
      HStack(spacing: 6) {
        ForEach(AnnotationTool.arrow.options, id: \.label) { option in
          let active = state.arrowStyle == option.style
          Button {
            state.editor?.applyStyle(option)
          } label: {
            VStack(spacing: 6) {
              Image(nsImage: arrowIcon(option.style))
              Text(option.label).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity).frame(height: 57)
              .background(
                (active ? Color.accentColor : .secondary).opacity(0.09),
                in: RoundedRectangle(cornerRadius: 8)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 8).strokeBorder(
                  active ? Color.accentColor : Color.primary.opacity(0.12))
              )
              .contentShape(Rectangle())
          }.buttonStyle(.plain).help(option.label).accessibilityLabel(option.label)
        }
      }
    }
    Toggle(
      L("Double Arrow"),
      isOn: Binding(
        get: { arrow?.doubleEnded ?? doubleDefault },
        set: { value in
          if state.inspectingArrow {
            state.editMark { $0.doubleEnded = value }
          } else {
            doubleDefault = value
          }
        })
    ).toggleStyle(.switch).guide(state.inspectingArrow ? .ends : nil)
    Group {
      let curvature = Binding<Double>(
        get: { Double(arrow?.curvature ?? state.canvas?.arrowBend ?? 0) },
        set: { amount in
          if state.inspectingArrow {
            state.editMark { $0.setBend(amount) }
          } else {
            state.canvas?.arrowBend = amount
            state.objectWillChange.send()
          }
        })
      let limit = max(
        80, abs(curvature.wrappedValue), Double(state.canvas?.source.size.width ?? 0) * 0.2)
      adjustment(
        L("Curvature"), value: curvature, range: -limit...limit,
        display: "\(Int(curvature.wrappedValue.rounded())) pt"
      ).guide(state.inspectingArrow ? .bend : nil)
    }
    Button {
      if state.inspectingArrow {
        state.editMark { mark in (mark.a, mark.b) = (mark.b, mark.a) }
      } else {
        reverseArrows.toggle()
      }
    } label: {
      Label(
        L("Reverse direction"),
        systemImage: arrow == nil && reverseArrows ? "checkmark" : "arrow.left.arrow.right"
      )
      .frame(maxWidth: .infinity)
    }.disabled(arrow?.doubleEnded ?? doubleDefault)
    Toggle(
      L("Arrow shadow"),
      isOn: Binding(
        get: { arrow?.arrowShadow ?? defaultShadow },
        set: { value in
          if state.inspectingArrow {
            state.editMark { $0.arrowShadow = value }
          } else {
            defaultShadow = value
          }
        })
    ).toggleStyle(.switch)
  }
}

private struct ImageProperties: View {
  @ObservedObject var state: EditorState

  var body: some View {
    if let canvas = state.canvas, let box = canvas.selectedImage {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text(L("Position")).font(.headline)
          Spacer()
          Text(
            verbatim:
              "\(Int((box.width * canvas.imageScale).rounded())) × \(Int((box.height * canvas.imageScale).rounded())) px"
          )
          .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        HStack(spacing: 6) {
          placement(.left, "arrow.left.to.line", canvas)
          placement(.above, "arrow.up.to.line", canvas)
          placement(.overlay, "square.on.square", canvas)
          placement(.below, "arrow.down.to.line", canvas)
          placement(.right, "arrow.right.to.line", canvas)
        }
        Toggle(
          L("Auto-expand canvas"),
          isOn: Binding(
            get: { canvas.expandsImages },
            set: { enabled in
              canvas.expandsImages = enabled
              state.objectWillChange.send()
            })
        ).toggleStyle(.switch).controlSize(.small)
        Text(L("Drag the handles to resize.")).font(.callout).foregroundStyle(.secondary)
        Button(L("Original size")) { canvas.positionImage(.overlay, originalSize: true) }
          .disabled(!canvas.expandsImages)
        Divider()
        HStack(spacing: 8) {
          ForEach([5, 4, 3, 0, 1, 2], id: \.self) { i in
            let colors = Backdrop.colors[i]
            Button {
              state.backdrop.wallpaper = nil
              state.backdrop.palette = i
            } label: {
              Circle().fill(
                LinearGradient(
                  colors: [Color(nsColor: colors.0), Color(nsColor: colors.1)],
                  startPoint: .bottomLeading, endPoint: .topTrailing)
              )
              .overlay { if i == 5 { Image(systemName: "circle.slash").foregroundStyle(.secondary) } }
              .overlay(Circle().strokeBorder(.secondary.opacity(0.35)))
              .frame(width: 24, height: 24)
              .overlay(
                Circle().stroke(Color.accentColor, lineWidth: 2).padding(-2)
                  .opacity(state.backdrop.wallpaper == nil && state.backdrop.palette == i ? 1 : 0))
            }.buttonStyle(.plain).help(backgroundName(i)).accessibilityLabel(backgroundName(i))
          }
        }
      }
    }
  }

  private func backgroundName(_ i: Int) -> String {
    switch i {
    case 3: return L("Black")
    case 4: return L("White")
    case 5: return L("Transparent")
    default: return L("Gradients") + " \(i + 1)"
    }
  }

  private func placement(_ side: ScreenshotPlacement, _ icon: String, _ canvas: Canvas) -> some View {
    Button {
      canvas.positionImage(side)
    } label: {
      Image(systemName: icon).frame(maxWidth: .infinity, minHeight: 21)
    }.help(L(side.rawValue)).accessibilityLabel(L(side.rawValue))
      .disabled(!canvas.expandsImages && side != .overlay)
  }
}
