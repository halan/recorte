import Testing

@Test func receiptPayersMatchWithoutASystemNameModel() {
  let detector = testDetector()
  for (line, expected) in [
    ("Iara Pinheiro", "Iara Pinheiro"),
    ("Pago por Iara Pinheiro", "Iara Pinheiro"),
    ("Pago por Iara Pinheiro R$ 20,00", "Iara Pinheiro"),
    ("PAGO POR NELLY VASQUES", "NELLY VASQUES"),
    ("Paid by Noor Abbott", "Noor Abbott"),
  ] {
    let hits = detector.regions(in: line)
    #expect(hits.map(\.category) == ["Full name"])
    #expect(hits.map { String(line[$0.range]) } == [expected])
  }
}

@Test func receiptTimestampsAreNotPhones() {
  let detector = testDetector()
  for timestamp in [
    "03/09/26 18:42", "03/09/2026 18:42", "09-03-2026 6:42 PM",
    "2026-09-03T18:42:34", "03.09.2026 às 18h42", "03/09/2026 18.42",
  ] {
    #expect(detector.regions(in: timestamp).isEmpty)
    let row = timestamp + " +55 (11) 95555-0123"
    let hits = detector.regions(in: row)
    #expect(hits.map(\.category) == ["Phone"])
    #expect(hits.map { String(row[$0.range]) } == ["+55 (11) 95555-0123"])
  }
}
