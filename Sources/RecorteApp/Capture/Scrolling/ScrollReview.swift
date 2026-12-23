import Capture
import SwiftUI

/// Session-only source strips and cut positions. Never serialize these into a shared image.
final class ScrollMetadata: Sendable {
  let document: ScrollDocument
  let scale: CGFloat
  let rows: Range<Int>

  init(_ document: ScrollDocument, scale: CGFloat, rows: Range<Int>? = nil) {
    self.document = document
    self.scale = scale
    self.rows = rows ?? 0..<document.height
  }

  func render() -> CGImage? { document.render(rows: rows) }
}

final class ScrollReviewWindow: NSWindow {
  var onDismiss: (() -> Void)?
  override func close() {
    let callback = onDismiss
    onDismiss = nil
    super.close()
    callback?()
  }
}

@MainActor final class ScrollReviewModel: ObservableObject {
  enum Focus: Equatable {
    case start, end
    case join(Int)
  }

  @Published private(set) var document: ScrollDocument
  @Published private(set) var cuts: ScrollCuts
  @Published private(set) var focus = Focus.end
  @Published private(set) var jump = 1
  @Published var fit = true
  @Published var showJoins = true
  @Published var snap: Bool
  @Published var exporting = false
  @Published var warning: String?
  let scale: CGFloat
  var finish: ((Data) -> Void)?
  var resume: ((ScrollDocument) -> Void)?
  var discard: (() -> Void)?
  var retake: ((Int) -> Void)?
  var metadata: ScrollMetadata { ScrollMetadata(document, scale: scale, rows: cuts.range) }

  convenience init(metadata: ScrollMetadata, snap: Bool) {
    self.init(metadata.document, scale: metadata.scale, snap: snap)
    cuts.set(metadata.rows.lowerBound, boundary: .start)
    cuts.set(metadata.rows.upperBound, boundary: .end)
  }

  init(_ document: ScrollDocument, scale: CGFloat, snap: Bool, warning: String? = nil) {
    self.document = document
    self.cuts = ScrollCuts(empty: document.emptyRows, scale: scale)
    self.scale = scale
    self.snap = snap
    self.warning = warning
  }

  var boundary: ScrollCuts.Boundary? {
    switch focus {
    case .start: return .start
    case .end: return .end
    case .join: return nil
    }
  }

  var selectedRow: Int {
    switch focus {
    case .start: return cuts.start
    case .end: return cuts.end
    case .join(let i): return document.joins[i].row
    }
  }

  func select(_ target: Focus, scrolling: Bool = true) {
    guard !exporting else { return }
    if case .join(let index) = target {
      guard document.joins.indices.contains(index) else { return }
      showJoins = true
    }
    focus = target
    if scrolling { jump += 1 }
  }

  func cut(at row: Int) {
    guard !exporting, let boundary else { return }
    cuts.set(row, boundary: boundary)
  }

  func nudge(_ delta: Int) {
    if case .join(let index) = focus {
      correct(index, offset: document.joins[index].adjustment + delta)
    } else {
      cut(at: selectedRow + delta)
    }
  }

  func correct(_ index: Int, offset: Int) {
    guard !exporting, document.joins.indices.contains(index) else { return }
    let row = document.joins[index].row
    guard document.adjust(join: index, by: offset) else { return }
    cuts.realign(empty: document.emptyRows, at: row)
  }

  func applyRetake(_ replacement: ScrollDocument, at index: Int) {
    let row = document.joins[index].row
    document = replacement
    cuts.realign(empty: replacement.emptyRows, at: row)
    select(.join(index))
  }

  func export() {
    guard !exporting, !cuts.range.isEmpty else { return }
    exporting = true
    let document = self.document
    let rows = cuts.range
    DispatchQueue.global(qos: .userInitiated).async {
      let data = document.render(rows: rows)?.pngData()
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.exporting = false
        if let data { self.finish?(data) } else { self.warning = L("Could not stitch the images.") }
      }
    }
  }
}

struct ScrollReview: View {
  @ObservedObject var model: ScrollReviewModel

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        Label(L("Scrolling capture"), systemImage: "rectangle.portrait.on.rectangle.portrait")
          .font(.headline)
        Text("\(model.document.width) × \(model.cuts.range.count) px")
          .monospacedDigit().foregroundStyle(.secondary)
        Spacer()
        Picker(L("Zoom"), selection: $model.fit) {
          Text(L("Fit width")).tag(true)
          Text(verbatim: "1:1").tag(false)
        }.pickerStyle(.segmented).labelsHidden().fixedSize()
      }.padding(.horizontal, 18).frame(height: 50)
      Divider()
      HStack(spacing: 0) {
        ScrollReviewViewport(model: model)
        Divider()
        VStack(alignment: .leading, spacing: 14) {
          Text(L("Trim capture")).font(.headline)
          HStack(spacing: 8) {
            target(.start, L("Start"), "arrow.up.to.line")
            target(.end, L("End"), "arrow.down.to.line")
          }
          Toggle(L("Snap to gaps"), isOn: $model.snap)
            .keyboardShortcut("g", modifiers: [])
          if let margin = model.cuts.firstMargin {
            Text(L("Top margin · %ld px", margin)).font(.callout).monospacedDigit()
          }
          Text(L("Click or drag a cut. Hold ⌥ for a manual cut. Use ↑ and ↓ for single pixels."))
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          Divider()
          Toggle(L("Show joins"), isOn: $model.showJoins)
            .disabled(model.document.joins.isEmpty)
          if model.document.joins.isEmpty {
            Text(L("Single frame")).foregroundStyle(.secondary)
            Spacer()
          } else {
            joinList
          }
          controls
          if let warning = model.warning {
            Label(warning, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
              .fixedSize(horizontal: false, vertical: true).font(.callout)
          }
        }.padding(16).frame(width: 256)
      }
      Divider()
      HStack {
        Button(L("Cancel")) { model.discard?() }.keyboardShortcut(.cancelAction)
        Spacer()
        if model.exporting { ProgressView().controlSize(.small) }
        Button(L("Continue scrolling")) { model.resume?(model.document) }
        Button(L("Use capture")) { model.export() }
          .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
      }.padding(.horizontal, 18).frame(height: 55)
    }
    .frame(minWidth: 740, minHeight: 575)
    .disabled(model.exporting)
  }

  func target(_ focus: ScrollReviewModel.Focus, _ title: String, _ icon: String) -> some View {
    Button {
      model.select(focus)
    } label: {
      Label(title, systemImage: icon).frame(maxWidth: .infinity)
        .frame(height: 26).background(
          model.focus == focus ? Color.accentColor : Color.secondary.opacity(0.1),
          in: RoundedRectangle(cornerRadius: 6)
        )
        .foregroundStyle(model.focus == focus ? Color.white : .primary)
    }.buttonStyle(.plain)
      .keyboardShortcut(focus == .start ? .upArrow : .downArrow, modifiers: .command)
      .accessibilityAddTraits(model.focus == focus ? .isSelected : [])
      .accessibilityValue(Text("\(focus == .start ? model.cuts.start : model.cuts.end) px"))
  }

  var joinList: some View {
    ScrollView {
      LazyVStack(spacing: 2) {
        ForEach(Array(model.document.joins.enumerated()), id: \.offset) { index, seam in
          Button {
            model.select(.join(index))
          } label: {
            HStack {
              Image(systemName: "scissors")
              Text(L("Join %ld", index + 1))
              Spacer()
              Text("\(seam.row) px").monospacedDigit().foregroundStyle(.secondary)
            }.padding(8)
              .background(
                model.focus == .join(index) ? Color.accentColor.opacity(0.16) : .clear,
                in: RoundedRectangle(cornerRadius: 7)
              ).contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
      }
    }.frame(minHeight: 54)
  }

  @ViewBuilder var controls: some View {
    if case .join(let index) = model.focus {
      let join = model.document.joins[index]
      VStack(alignment: .leading, spacing: 8) {
        Text(L("Repair join %ld", index + 1)).font(.headline)
        adjustment(value: join.adjustment, limits: join.limits)
        HStack {
          Text(L("Restore rows")).font(.caption)
          Spacer()
          Button(L("Reset")) { model.correct(index, offset: 0) }.controlSize(.small)
            .disabled(join.adjustment == 0)
          Spacer()
          Text(L("Skip rows")).font(.caption)
        }
        if let retake = model.retake {
          Button {
            retake(index)
          } label: {
            Label(L("Recapture this join"), systemImage: "viewfinder").frame(maxWidth: .infinity)
          }
        }
      }
    } else {
      Text(model.focus == .end ? L("Last row") : L("First row")).font(.headline)
      let limits =
        model.focus == .end
        ? (model.cuts.start + 1)...model.document.height
        : 0...(model.cuts.end - 1)
      adjustment(value: model.selectedRow, limits: limits)
    }
  }

  func adjustment(value: Int, limits: ClosedRange<Int>) -> some View {
    HStack {
      Button {
        model.nudge(-1)
      } label: {
        Image(systemName: "minus")
      }
      .disabled(value <= limits.lowerBound).accessibilityLabel(L("Decrease by one pixel"))
      Spacer()
      Text("\(value) px").monospacedDigit()
      Spacer()
      Button {
        model.nudge(1)
      } label: {
        Image(systemName: "plus")
      }
      .disabled(value >= limits.upperBound).accessibilityLabel(L("Increase by one pixel"))
    }
  }
}
