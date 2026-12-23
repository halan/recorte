import RecortePII
import Testing

@Test func publicDetectorKeepsOriginalIndicesAcrossLines() {
  let text = "👋 Nome: Ana Silva\r\n\nSenha: demo\u{2028}📨 qa@example.org\nAna Silva"
  for detector in [SensitiveTextDetector(), SensitiveTextDetector(useSystemNames: false)] {
    let hits = detector.regions(in: text)
    #expect(hits.map(\.category) == ["Full name", "Secret", "Email", "Full name"])
    #expect(
      hits.map { String(text[$0.range]) } == [
        "Ana Silva", "Senha: demo", "qa@example.org", "Ana Silva",
      ])
    #expect(hits.last?.range.upperBound == text.endIndex)
    #expect(detector.regions(in: "Ana\nSilva").isEmpty)
    #expect(detector.regions(in: "").isEmpty)
  }
}
