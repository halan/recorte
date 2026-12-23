import ImageEditing
import Privacy
import RecortePII
import Vision

/// Detect coherent text spans locally, only when the editor's masking tool is active.
package struct VisionMaskTargets {
  package init() {}

  package func detect(in source: CGImage, displayedAt size: CGSize) throws -> MaskTargets {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["en-US", "pt-BR"]
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: source).perform([request])
    let detector = SensitiveTextDetector()
    var builder = MaskTargets.Builder(size: size)
    for line in request.results ?? [] {
      guard let candidate = line.topCandidates(1).first else { continue }
      let text = candidate.string
      let spans = detector.regions(in: text).map(\.range)
      builder.addLine(text, groups: spans) { range in
        guard let rect = try? candidate.boundingBox(for: range)?.boundingBox else { return nil }
        return CGRect(
          x: rect.minX * size.width, y: rect.minY * size.height,
          width: rect.width * size.width, height: rect.height * size.height)
      }
    }
    return builder.build()
  }
}
