import ImageEditing
import SwiftUI

struct MaskProperties: View {
  @ObservedObject var state: EditorState

  private var active: AnnotationTool? {
    state.masks.count == 0 ? state.selected : state.masks.effect
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label(L("Privacy"), systemImage: "eye.slash").font(.title3.bold())
          .lineLimit(1).minimumScaleFactor(0.85)
        Spacer()
        if state.masks.loading {
          ProgressView().controlSize(.small).help(L("Finding text…"))
        }
        if state.maskCount > 0 { selectionMenu }
      }
      HStack(spacing: 6) {
        ForEach([AnnotationTool.blackout, .pixelate, .blur], id: \.self) { effect in
          effectButton(effect)
        }
      }
      Toggle(
        L("Snap to text and objects"),
        isOn: Binding(
          get: { state.masks.snapping },
          set: { if $0 != state.masks.snapping { state.editor?.toggleMaskSnap() } }
        )
      ).toggleStyle(.switch).controlSize(.small)
        .help(L("Snap to text and objects (G). Hold ⌥ to draw freely.")).guide(.maskSnap)
      if state.masks.matches > 0 { matches }
      if state.masks.sensitive && active != .blackout {
        Button {
          state.editor?.setMaskStyle(.blackout)
        } label: {
          Label(L("Switch to opaque cover"), systemImage: "exclamationmark.shield.fill")
            .foregroundStyle(.orange)
        }.buttonStyle(.plain)
      }
      Divider()
      if let review = state.privacy {
        PrivacyProperties(state: state, review: review, scan: review.scan)
      } else {
        Button {
          state.editor?.reviewPrivacy()
        } label: {
          if case .detected(let count) = state.privacyIndicator {
            Label(L("Privacy review") + " (\(count))", systemImage: "eye.slash")
              .frame(maxWidth: .infinity)
          } else {
            Label(L("Find sensitive data"), systemImage: "text.magnifyingglass")
              .frame(maxWidth: .infinity)
          }
        }.controlSize(.large)
        if state.privacyIndicator == .incomplete {
          Text(L("Scan incomplete. Check the image.")).foregroundStyle(.orange)
        }
        Text(L("Drag over the image to add a mask."))
        Text(L("Shift-click to select multiple masks."))
        Text(L("Drag the handles to resize."))
      }
      Text(L("Check for missed data. Only blackout fully covers the selected pixels."))
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
  }

  private var selectionMenu: some View {
    Menu {
      Button(L("Select all masks")) { state.canvas?.selectAllMasks() }
      Button(L("Clear selection")) { state.canvas?.clearSelection() }
        .disabled(state.masks.count == 0)
    } label: {
      Label("\(state.masks.count)/\(state.maskCount)", systemImage: "checkmark.square")
        .monospacedDigit()
    }.menuStyle(.borderlessButton).fixedSize()
      .accessibilityLabel(L("Masks")).accessibilityValue(L("%ld selected", state.masks.count))
      .help(L("%ld selected", state.masks.count) + " · " + L("Shift-click to select multiple masks."))
  }

  private func effectButton(_ effect: AnnotationTool) -> some View {
    let selected = active == effect
    let info = effect.presentation
    return Button {
      state.editor?.setMaskStyle(effect)
    } label: {
      VStack(spacing: 6) {
        MaskEffectIcon(effect: effect, size: 16).frame(height: 19).accessibilityHidden(true)
        Text(info.title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
      }
      .frame(maxWidth: .infinity).frame(height: 56).contentShape(Rectangle())
      .background(
        selected ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08),
        in: RoundedRectangle(cornerRadius: 8)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .strokeBorder(selected ? Color.accentColor : .secondary.opacity(0.15)))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(info.title).accessibilityAddTraits(selected ? .isSelected : [])
    .help(info.title + " (" + info.shortcut.uppercased() + ")")
    .guide(effect == .blackout ? .opaque : nil)
  }

  private var matches: some View {
    VStack(spacing: 8) {
      HStack {
        Button {
          state.canvas?.revealNextMatch()
        } label: {
          Image(systemName: "arrow.right.circle").font(.system(size: 15))
        }.buttonStyle(.plain).help(L("Show next match")).accessibilityLabel(L("Show next match"))
        Button(L("Mask %ld more", state.masks.matches)) { state.canvas?.applyMatches() }
          .buttonStyle(.borderedProminent)
      }
      Button(L("Keep visible")) { state.canvas?.skipMatches() }.buttonStyle(.link)
    }.padding(10).frame(maxWidth: .infinity)
      .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
  }
}
