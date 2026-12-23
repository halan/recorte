import Combine
import ImageEditing
import Privacy
import SwiftUI

/// Suggestions refer to ordinary editable masks. The mark list is authoritative
/// for selection, including after a delete, undo, or redo.
@MainActor
final class EditorPrivacy: ObservableObject {
  let scan: PrivacyScan
  weak var editor: Editor?
  @Published private(set) var findings = [Finding]()
  @Published private(set) var pending = true
  private var observation: AnyCancellable?

  init(_ scan: PrivacyScan, editor: Editor, previous: [Finding] = []) {
    self.findings = previous
    self.scan = scan
    self.editor = editor
  }

  func start() {
    scan.start()
    observation = scan.$findings.receive(on: DispatchQueue.main).sink { [weak self] results in
      guard let self, scan.complete, !scan.running else { return }
      refresh(results)
    }
  }

  private func refresh(_ results: [Finding]) {
    guard let editor, editor.state.privacy === self else { return }
    let canvas = editor.canvas
    let old = findings.map { item in
      var copy = item
      copy.selected = index(item) != nil
      return copy
    }
    let updated = ScanResult(findings: results, incomplete: scan.failed)
      .merging(previous: old, rules: scan.book.rules)
    let ignored = Set(scan.book.rules.entries.filter { $0.action == .ignore }.map(\.id))
    let removals = Set(
      old.compactMap { item in
        item.signature.map(ignored.contains) == true ? item.id : nil
      })
    if !scan.failed && canvas.marks.contains(where: { $0.findingID.map(removals.contains) == true }) {
      canvas.checkpoint()
      canvas.clearSelection()
      canvas.coverage.dismiss(removals)
      canvas.marks.removeAll { $0.findingID.map(removals.contains) == true }
      canvas.needsDisplay = true
    }
    let additions = updated.filter { $0.selected && index($0) == nil }
    findings = updated
    if !additions.isEmpty { apply(additions) }
    pending = false
    editor.state.objectWillChange.send()
  }

  func index(_ finding: Finding) -> Int? {
    editor?.canvas.marks.firstIndex { $0.findingID == finding.id }
  }

  func box(_ finding: Finding) -> CGRect {
    guard let canvas = editor?.canvas else { return .zero }
    if let i = index(finding) { return canvas.marks[i].extent }
    return finding.rect.applying(
      CGAffineTransform(
        scaleX: canvas.source.size.width / CGFloat(scan.source.width),
        y: canvas.source.size.height / CGFloat(scan.source.height)))
  }

  func apply(_ items: [Finding]) {
    guard let editor, !items.isEmpty else { return }
    let canvas = editor.canvas
    let kind = canvas.tool.isMask ? canvas.tool : AnnotationTool.pixelate
    let start = canvas.marks.count
    let valid = items.filter { box($0).intersects(CGRect(origin: .zero, size: canvas.source.size)) }
    // A scan can complete after the user has switched to another annotation.
    guard
      canvas.applyMasks(
        valid.map(box), kind: kind, sensitive: true, trackTargets: false,
        selectAdded: editor.state.showingMasks)
    else { return }
    for (i, item) in zip(start..<canvas.marks.count, valid) {
      canvas.marks[i].findingID = item.id
      canvas.protect(canvas.marks[i].extent, id: item.id)
    }
  }

  func toggle(_ item: Finding) {
    guard let canvas = editor?.canvas else { return }
    if let i = index(item) {
      canvas.checkpoint()
      canvas.clearSelection()
      canvas.coverage.dismiss([item.id])
      canvas.marks.remove(at: i)
      canvas.needsDisplay = true
    } else {
      apply([item])
    }
  }

  func reveal(_ item: Finding) {
    guard let canvas = editor?.canvas else { return }
    let rect = box(item)
    canvas.selectMasks(Set([index(item)].compactMap { $0 }))
    canvas.scrollToVisible(
      rect.applying(CGAffineTransform(scaleX: canvas.zoom, y: canvas.zoom))
        .offsetBy(dx: canvas.area.minX, dy: canvas.area.minY).insetBy(dx: -18, dy: -18))
  }
}

struct PrivacyProperties: View {
  @ObservedObject var state: EditorState
  @ObservedObject var review: EditorPrivacy
  @ObservedObject var scan: PrivacyScan
  @State private var managing = false
  @State private var draft: RuleDraft?

  private func rule(_ item: Finding, _ signature: RuleSignature, _ action: RuleAction) {
    let existing = scan.book.rules.entries.first { $0.id == signature }
    draft = RuleDraft(
      signature: signature, category: item.category, action: action,
      label: existing?.label ?? "")
  }

  @ViewBuilder private var status: some View {
    if scan.running || review.pending {
      ProgressView(L("Scanning locally…")).controlSize(.small)
    } else if scan.failed {
      Text(L("Privacy review"))
    } else {
      Text(review.findings.isEmpty ? L("No suggestions") : L("%ld detected", review.findings.count))
        .font(.headline)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        status
        Spacer()
        Button {
          state.editor?.reviewPrivacy(rescan: true)
        } label: {
          Image(systemName: "arrow.clockwise")
        }.help(L("Scan again")).accessibilityLabel(L("Scan again"))
          .disabled(scan.running || review.pending)
      }
      if scan.failed && !scan.running && !review.pending {
        Text(L("Scan incomplete. Check the image.")).foregroundStyle(.orange)
      }
      if let canvas = state.canvas, !canvas.pendingTargets().isEmpty {
        Label(
          L("Regions to review · %ld", canvas.pendingRegions.count),
          systemImage: "exclamationmark.triangle"
        ).foregroundStyle(.orange)
      }
      ForEach(Array(review.findings.enumerated()), id: \.element.id) { offset, item in
        HStack(spacing: 7) {
          Toggle(
            L(item.category),
            isOn: Binding(
              get: { review.index(item) != nil }, set: { _ in review.toggle(item) }
            )
          ).labelsHidden().toggleStyle(.checkbox)
          Button {
            review.reveal(item)
          } label: {
            HStack(spacing: 7) {
              Text(String(offset + 1)).font(.caption.bold()).frame(width: 20, height: 20)
                .background(Color.accentColor.opacity(0.16), in: Circle())
              Text(L(item.category)).lineLimit(2)
            }
          }.buttonStyle(.plain)
          Spacer()
          if let signature = item.signature {
            Menu {
              Button(L("Always mask this value…")) { rule(item, signature, .mask) }
              Button(L("Ignore this value…")) { rule(item, signature, .ignore) }
            } label: {
              Image(systemName: "ellipsis.circle")
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
              .help(L("Privacy rule")).accessibilityLabel(L("Privacy rule"))
          }
        }.padding(.vertical, 3)
      }
      Button {
        managing = true
      } label: {
        Label(L("Privacy rules…"), systemImage: "slider.horizontal.3")
      }.buttonStyle(.link)
    }
    .sheet(isPresented: $managing) {
      RuleManager(book: scan.book, asSheet: true).frame(width: 470, height: 410)
    }
    .sheet(item: $draft) { RuleForm(book: scan.book, draft: $0) }
  }
}
