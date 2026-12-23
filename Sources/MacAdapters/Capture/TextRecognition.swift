import Foundation
import Vision

package func recognizeText(_ cg: CGImage, barcodes: Bool = true) throws -> String {
  let text = VNRecognizeTextRequest()
  text.recognitionLevel = .accurate
  text.automaticallyDetectsLanguage = true
  text.usesLanguageCorrection = true
  let codes = VNDetectBarcodesRequest()
  try VNImageRequestHandler(cgImage: cg).perform(barcodes ? [text, codes] : [text])
  let rows = text.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
  return (rows + (codes.results?.compactMap { $0.payloadStringValue } ?? [])).joined(
    separator: "\n")
}
