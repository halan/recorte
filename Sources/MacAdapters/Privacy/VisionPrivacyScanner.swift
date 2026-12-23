import Privacy
import RecortePII
import Vision

package struct VisionPrivacyScanner: PrivacyScanning {
  package init() {}

  package func scan(_ source: CGImage, rules: PrivacyRules) -> ScanResult {
    let text = VNRecognizeTextRequest()
    text.recognitionLanguages = ["en-US", "pt-BR"]
    text.usesLanguageCorrection = false
    let faces = VNDetectFaceRectanglesRequest()
    let codes = VNDetectBarcodesRequest()
    var results = [Finding]()
    var incomplete = false
    func add(_ category: String, _ rect: CGRect, signature: RuleSignature? = nil) {
      let rect = VNImageRectForNormalizedRect(rect, source.width, source.height)
      let padding = max(4, rect.height * 0.12)
      let area = rect.insetBy(dx: -padding, dy: -padding).integral.intersection(
        CGRect(x: 0, y: 0, width: source.width, height: source.height))
      if !area.isEmpty {
        results.append(Finding(category: category, rect: area, signature: signature))
      }
    }
    let handler = VNImageRequestHandler(cgImage: source)
    for request in [text, faces, codes] as [VNRequest] {
      do { try handler.perform([request]) } catch { incomplete = true }
    }
    let detector = SensitiveTextDetector()
    for line in text.results ?? [] {
      guard let candidate = line.topCandidates(1).first else { continue }
      let value = candidate.string
      let automatic = detector.regions(in: value)
      for hit in rules.apply(to: automatic, in: value) {
        let rect = try? candidate.boundingBox(for: hit.range)?.boundingBox
        add(hit.category, rect ?? line.boundingBox, signature: hit.signature)
      }
    }
    for face in faces.results ?? [] { add("Face", face.boundingBox) }
    for code in codes.results ?? [] { add("Barcode", code.boundingBox) }

    return ScanResult(findings: results, incomplete: incomplete)
  }
}
