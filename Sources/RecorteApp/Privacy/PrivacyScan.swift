import Combine
import MacAdapters
import Privacy
import SwiftUI

@MainActor final class PrivacyScan: ObservableObject {
  let source: CGImage
  struct CoveredPreview {
    let pixels: CGImage
    let label: String
  }
  @Published private(set) var coveredPreview: CoveredPreview?
  var previewPixels: CGImage { coveredPreview?.pixels ?? source }

  // Freeze the selected mask set until the user explicitly restores the original.
  func coverPreview() -> Bool {
    let targets = findings.filter(\.selected)
    guard complete, !running, !failed, !targets.isEmpty,
      let pixels = maskedImage(source, findings: targets, style: .cover)
    else { return false }
    let email = targets.count == 1 && targets.first?.category == "Email"
    coveredPreview = CoveredPreview(
      pixels: pixels, label: email ? L("1 email hidden") : L("%ld covered", targets.count))
    return true
  }

  func restorePreview() { coveredPreview = nil }

  @Published private(set) var findings = [Finding]()
  @Published private(set) var running = false
  @Published private(set) var failed = false
  @Published private(set) var complete = false
  let book: PrivacyRuleBook
  private var observation: AnyCancellable?

  private let scanner: any PrivacyScanning

  init(
    _ image: CGImage, book: PrivacyRuleBook, scanner: any PrivacyScanning = VisionPrivacyScanner()
  ) {
    self.scanner = scanner
    source = image
    self.book = book
  }

  func start() {
    guard observation == nil else { return }
    observation = book.$rules.sink { [weak self] rules in self?.detect(rules) }
  }

  // Rescan from pixels when a rule changes, without retaining OCR strings in the preview.
  private func detect(_ rules: PrivacyRules) {
    guard !running else { return }
    running = true
    DispatchQueue.global(qos: .userInitiated).async { [weak self, source, scanner] in
      let result = scanner.scan(source, rules: rules)
      DispatchQueue.main.async {
        guard let self else { return }
        self.running = false
        guard self.book.rules == rules else {
          self.detect(self.book.rules)
          return
        }
        self.findings = result.findings
        self.failed = result.incomplete
        self.complete = true
      }
    }
  }
}
