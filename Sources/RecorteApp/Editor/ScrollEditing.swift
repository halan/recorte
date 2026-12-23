import AppKit
import SwiftUI

extension Canvas {
  var canAdjustJoins: Bool { marks.isEmpty && pendingTargets().isEmpty }
}

extension Editor {
  func editScroll() {
    canvas.finishText()
    guard let source = canvas.scrollMetadata, canvas.canAdjustJoins, !canvas.dragging,
      state.scrollEdit == nil, let root = contentView
    else { return }
    let model = ScrollReviewModel(metadata: source, snap: UserDefaults.standard.bool(forKey: "scrollSnap"))
    model.discard = { [weak self] in self?.endScrollEdit() }
    model.finish = { [weak self, weak model] data in
      guard let self, let model, self.state.scrollEdit === model,
        let image = NSImage(captureData: data, scale: model.scale)
      else { return }
      self.canvas.checkpoint()
      self.endScrollEdit()
      self.replaceScroll(model.metadata, image: image)
    }
    if !source.document.joins.isEmpty { model.select(.join(0)) }
    state.scrollEdit = model
    let surface = NSHostingView(rootView: ScrollReviewViewport(model: model))
    surface.sizingOptions = []
    surface.translatesAutoresizingMaskIntoConstraints = false
    root.addSubview(surface)
    NSLayoutConstraint.activate([
      surface.leadingAnchor.constraint(equalTo: viewport.leadingAnchor),
      surface.trailingAnchor.constraint(equalTo: viewport.trailingAnchor),
      surface.topAnchor.constraint(equalTo: viewport.topAnchor),
      surface.bottomAnchor.constraint(equalTo: viewport.bottomAnchor),
    ])
    scrollSurface = surface
    viewport.isHidden = true
    root.layoutSubtreeIfNeeded()
  }

  private func endScrollEdit() {
    scrollSurface?.removeFromSuperview()
    scrollSurface = nil
    viewport.isHidden = false
    state.scrollEdit = nil
    makeFirstResponder(canvas)
  }

  func replaceScroll(_ metadata: ScrollMetadata?, image: NSImage) {
    state.privacy = nil
    canvas.replaceScroll(metadata, image: image)
    state.locatingText = false
    choose(state.selected)
    zoomTo(nil)
  }
}

struct ScrollInspector: View {
  @ObservedObject var model: ScrollReviewModel

  var body: some View {
    let review = ScrollReview(model: model)
    VStack(alignment: .leading, spacing: 12) {
      Label(L("Adjust joins"), systemImage: "rectangle.split.1x2").font(.headline)
      EditorSidebarScroll {
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            review.target(.start, L("Start"), "arrow.up.to.line")
            review.target(.end, L("End"), "arrow.down.to.line")
          }
          Toggle(L("Snap to gaps"), isOn: $model.snap).keyboardShortcut("g", modifiers: [])
          Divider()
          if !model.document.joins.isEmpty {
            Toggle(L("Show joins"), isOn: $model.showJoins)
            review.joinList.frame(height: 120)
          }
          review.controls
          if let warning = model.warning { Text(warning).foregroundStyle(.orange) }
        }
      }
      HStack {
        Button(L("Cancel")) { model.discard?() }.keyboardShortcut(.cancelAction)
        Spacer()
        if model.exporting { ProgressView().controlSize(.small) }
        Button(L("Apply")) { model.export() }
          .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
      }
    }.padding(16).disabled(model.exporting)
      .background(Color(nsColor: .windowBackgroundColor))
  }
}

struct ScrollEditFooter: View {
  @ObservedObject var model: ScrollReviewModel

  var body: some View {
    VStack(spacing: 6) {
      Picker(L("Zoom"), selection: $model.fit) {
        Text(L("Fit width")).tag(true)
        Text(verbatim: "1:1").tag(false)
      }.pickerStyle(.segmented).labelsHidden().fixedSize()
      Text(verbatim: "\(model.document.width) × \(model.cuts.range.count) px")
        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
    }
  }
}
