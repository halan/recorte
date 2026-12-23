import Privacy
import SwiftUI

struct RuleDraft: Identifiable {
  let id = UUID()
  var signature: RuleSignature?
  var category = "Custom text"
  var action = RuleAction.mask
  var label = ""
}

struct RuleForm: View {
  @ObservedObject var book: PrivacyRuleBook
  @State var draft: RuleDraft
  @Environment(\.dismiss) private var dismiss
  @State private var value = ""

  private var signature: RuleSignature? { draft.signature ?? book.rules.signature(for: value) }
  private var canSave: Bool {
    guard let signature else { return false }
    return book.rules.signature(for: draft.label) != signature
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label(L("Privacy rule"), systemImage: "shield").font(.title2.bold())
      if draft.signature == nil {
        SecureField(L("Text or number to match"), text: $value)
        Text(
          L(
            "Enter the complete value on one line. Phone and card formatting can vary. Credentials are case-sensitive."
          )
        )
        .font(.callout).foregroundStyle(.secondary)
      } else {
        Text(L("Selected value · %@", L(draft.category)))
      }
      Picker(L("Action"), selection: $draft.action) {
        Text(L("Always mask")).tag(RuleAction.mask)
        Text(L("Ignore")).tag(RuleAction.ignore)
      }.pickerStyle(.segmented)
      if draft.action == .ignore {
        Text(L("Matching values will be visible in this and future reviews."))
          .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
      } else {
        Text(L("Automatically select a mask when this text is recognized."))
          .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      TextField(L("Label (optional)"), text: $draft.label)
      Text(L("Labels are visible. Use a nickname without sensitive data."))
        .font(.caption).foregroundStyle(.secondary)
      HStack {
        Spacer()
        Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(L("Save rule")) {
          guard let signature, canSave else { return }
          book.update {
            $0.set(signature, action: draft.action, category: draft.category, label: draft.label)
          }
          value = ""
          dismiss()
        }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(!canSave)
      }
    }.padding(22).frame(width: 422)
  }
}
