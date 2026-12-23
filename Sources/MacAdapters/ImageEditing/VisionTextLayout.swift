import ImageEditing
import Vision

package struct VisionTextLayout: TextLayoutDetecting {
  package init() {}

  package func layout(of source: CGImage, displayedAt size: CGSize) throws -> TextLayout {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .fast
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: source).perform([request])
    let bounds = CGRect(origin: .zero, size: size)
    func map(_ rect: CGRect) -> CGRect {
      CGRect(
        x: rect.minX * size.width, y: rect.minY * size.height,
        width: rect.width * size.width, height: rect.height * size.height
      ).intersection(bounds)
    }
    let lines = (request.results ?? []).compactMap { observation -> TextLayout.Line? in
      guard let candidate = observation.topCandidates(1).first else { return nil }
      let value = candidate.string
      var words = [CGRect]()
      value.enumerateSubstrings(in: value.startIndex..<value.endIndex, options: .byWords) {
        _, range, _, _ in
        if let box = try? candidate.boundingBox(for: range) {
          let rect = map(box.boundingBox)
          if !rect.isEmpty { words.append(rect) }
        }
      }
      if words.isEmpty { words = [map(observation.boundingBox)] }
      return TextLayout.Line(words: words)
    }
    return TextLayout(lines: lines)
  }
}
