import Privacy
import SwiftUI

struct RuleManager: View {
  @ObservedObject var book: PrivacyRuleBook
  @State private var draft: RuleDraft?
  @State private var removing: PrivacyRule?
  var asSheet = false
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label(L("Privacy rules"), systemImage: "shield").font(.title2.bold())
        Spacer()
        Button {
          draft = RuleDraft()
        } label: {
          Label(L("Add rule…"), systemImage: "plus")
        }
      }
      Text(
        L(
          "Rules match recognized text on this Mac. Each value is stored as a fingerprint. Labels are visible."
        )
      )
      .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          ForEach([RuleAction.mask, .ignore], id: \.self) { action in
            let rows = book.rules.entries.filter { $0.action == action }
            VStack(alignment: .leading, spacing: 10) {
              HStack {
                Label(
                  action == .mask ? L("Always mask") : L("Ignore"),
                  systemImage: action == .mask ? "eye.slash" : "eye"
                )
                .font(.headline)
                Spacer()
                Text(String(rows.count)).monospacedDigit().foregroundStyle(.secondary)
              }
              if rows.isEmpty { Text(L("No rules")).foregroundStyle(.secondary) }
              ForEach(rows) { rule in
                Divider()
                HStack {
                  Text(rule.label.isEmpty ? L(rule.category) : rule.label).lineLimit(1)
                  Text(rule.id.digest.prefix(3).map { String(format: "%02X", $0) }.joined())
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                  Spacer()
                  Button(L("Edit")) {
                    draft = RuleDraft(
                      signature: rule.id, category: rule.category,
                      action: rule.action, label: rule.label)
                  }
                  Button {
                    removing = rule
                  } label: {
                    Image(systemName: "trash")
                  }
                  .help(L("Remove")).accessibilityLabel(L("Remove"))
                }.buttonStyle(.borderless)
              }
            }.padding(14)
              .background(
                Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10)
              )
              .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.1)))
          }
        }
      }
      if asSheet {
        HStack {
          Spacer()
          Button(L("Done")) { dismiss() }.keyboardShortcut(.defaultAction)
        }
      }
    }.padding(20)
      .sheet(item: $draft) { RuleForm(book: book, draft: $0) }
      .alert(
        L("Remove this rule?"),
        isPresented: Binding(
          get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing
      ) { rule in
        Button(L("Cancel"), role: .cancel) {}
        Button(L("Remove"), role: .destructive) { book.update { $0.remove(rule.id) } }
      }
  }
}
