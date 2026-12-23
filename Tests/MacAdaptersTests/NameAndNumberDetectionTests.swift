import Foundation
import MacAdapters
import RecortePII
import Testing

private func systemNames() -> PersonalNameDetector {
  PersonalNameDetector(tagger: SystemNameTagger())
}

@Test func sensitiveLines() {
  let detector = SensitiveTextDetector(names: systemNames())
  for text in [
    "demo@example.org", "123.456.789-00", "12.345.678/0001-00", "+55 (85) 99999-0000",
    "4111 1111 1111 1111", "senha: sample",
  ] {
    #expect(!detector.regions(in: text).isEmpty)
  }
  #expect(detector.regions(in: "Sample 12 of 90").isEmpty)
}

@Test func fullNamesInPortugueseAndEnglish() {
  let detector = systemNames()
  for name in [
    "Maria da Silva", "João Pedro dos Santos", "Ana Luísa Souza-Lima", "Júlia D’Ávila",
    "Luís Antônio de Oliveira Pereira", "ANDRÉ DOS SANTOS", "Jane Doe", "Mary Jane Watson",
    "James O’Neill", "Anne-Marie Carter", "Emma R. Smith", "Li Wei", "Carolina Ferreira",
    "MARTA DIANA RAMOS CAVALCANTE", "MATEUS ANDRZ MORAES DAMASCENO", "Emma Stone", "André Neves",
    "Davi Marques", "Charles Dickens",
  ] {
    #expect(detector.ranges(in: name).map { String(name[$0]) } == [name], "Missed \(name)")
  }
}

@Test func namesInContext() {
  let detector = systemNames()
  for (line, expected) in [
    ("Nome completo: Júlia da Paz", ["Júlia da Paz"]),
    ("Full name: taylor o'connor", ["taylor o'connor"]),
    ("Cliente: Ana Silva • ativo", ["Ana Silva"]),
    ("Enviado por Amanda Souza ontem", ["Amanda Souza"]),
    ("Invited Mary Smith and James Brown", ["Mary Smith", "James Brown"]),
    ("👤 Felipe dos Santos • 09:44", ["Felipe dos Santos"]),
    ("Jane Doe updated a file.", ["Jane Doe"]),
    ("Contato: Lucas-Mendes", ["Lucas-Mendes"]),
  ] {
    #expect(
      detector.ranges(in: line).map { String(line[$0]) } == expected, "Unexpected region in \(line)"
    )
  }
}

@Test func ignoreTitlesAndSingleNames() {
  let detector = systemNames()
  for line in [
    "Ana", "James", "Nome: Pedro", "Full name", "Dados Pessoais", "Contact Details",
    "Sample Workspace", "Video Editor", "São Paulo", "Rio de Janeiro", "Banco do Brasil",
    "Dados de Pagamento", "System Settings", "Area de Trabalho", "Screen Ruler",
    "Data de Nascimento", "Save Changes", "Personal Information", "Open Preferences",
    "Apple Inc", "New York", "Conta Corrente", "Privacy Review", "Nome Sobrenome",
    "Joao.Silva@example.org", "Arquivo Novo", "Record Screen", "Copy PNG",
  ] {
    #expect(detector.ranges(in: line).isEmpty, "False match in \(line)")
  }
}

@Test func localAndInternationalPhonesAndCards() {
  let detector = SensitiveTextDetector(names: systemNames())
  let cases = [
    ("+55 (85) 99999-0000", "Phone"), ("(11) 3456-7890", "Phone"),
    ("55 11 91234-5678", "Phone"), ("11987654321", "Phone"),
    ("+1 (202) 555-0123", "Phone"), ("202.555.0123", "Phone"),
    ("+44 20 7946 0958", "Phone"), ("4111 1111 1111 1111", "Card number"),
    ("5555-5555-5555-4444", "Card number"), ("378282246310005", "Card number"),
    ("3782 822463 10005", "Card number"), ("•••• •••• •••• 4242", "Card number"),
    ("123.456.789-00", "CPF / CNPJ"), ("12.345.678/0001-00", "CPF / CNPJ"),
  ]
  for (value, kind) in cases {
    let hits = detector.regions(in: value)
    #expect(hits.map(\.category) == [kind], "Category for \(value)")
    #expect(hits.first?.range == value.startIndex..<value.endIndex, "Partial match for \(value)")
  }
}

@Test func independentSensitiveFieldsOnOneLine() {
  let line = "Maria da Silva | +55 (85) 99999-0000 | 4111 1111 1111 1111 | demo@example.org"
  let hits = SensitiveTextDetector(names: systemNames()).regions(in: line)
  #expect(hits.map(\.category) == ["Full name", "Phone", "Card number", "Email"])
  #expect(
    hits.map { String(line[$0.range]) } == [
      "Maria da Silva", "+55 (85) 99999-0000",
      "4111 1111 1111 1111", "demo@example.org",
    ])
}

@Test func mixedNumberFormatsAndFalsePositives() {
  let detector = SensitiveTextDetector(names: systemNames())
  let line = "Tel: +1 202 555 0123 4111 1111 1111 1111"
  let hits = detector.regions(in: line)
  #expect(hits.map(\.category) == ["Phone", "Card number"])
  #expect(hits.map { String(line[$0.range]) } == ["+1 202 555 0123", "4111 1111 1111 1111"])
  for gap in ["\u{00a0}", "\u{2009}", "\u{202f}"] {
    let card = ["4111", "1111", "1111", "1111"].joined(separator: gap)
    #expect(detector.regions(in: card).map(\.category) == ["Card number"])
  }
  for value in [
    "16/12/2026", "2026-12-16", "192.168.0.1", "São José dos Campos", "Pedido: 00001234",
  ] {
    #expect(detector.regions(in: value).isEmpty)
  }
  let shared = "Ana e João Silva"
  #expect(detector.regions(in: shared).map { String(shared[$0.range]) } == ["Ana", "João Silva"])
  let people = "Maria de Souza e Pedro Santos"
  #expect(
    detector.regions(in: people).map { String(people[$0.range]) } == [
      "Maria de Souza", "Pedro Santos",
    ])
}

@Test func completeLongAndPartiallyHiddenCardNumbers() {
  let detector = SensitiveTextDetector(names: systemNames())
  for number in [
    "1234 5678 9012 3456 789", "1234-5678-9012-3456-78", "1234567890123456789",
    "4111 **** **** 1111", "4111 11•• •••• 1111", "411111XXXXXX1111", "***** 1234",
    "4111-1111-XXXX-1111", "●●●● 4242",
  ] {
    let line = "Card: \(number) | Plan: Basic"
    let hits = detector.regions(in: line)
    #expect(hits.map(\.category) == ["Card number"], "Category for \(number)")
    #expect(hits.map { String(line[$0.range]) } == [number], "Partial mask for \(number)")
  }
  for (line, matches) in [
    ("4111 1111 1111 1111 12/30", ["4111 1111 1111 1111"]),
    ("4111 1111 1111 1111 202 555 0123", ["4111 1111 1111 1111", "202 555 0123"]),
    ("(202) 555-0123 **** 4242", ["(202) 555-0123", "**** 4242"]),
    ("4111 **** **** 1111 | CVV: 123", ["4111 **** **** 1111", "CVV: 123"]),
  ] {
    #expect(
      detector.regions(in: line).map { String(line[$0.range]) } == matches, "Fields in \(line)")
  }
}

@Test func apostrophesAndLabeledSecurityCodes() {
  let detector = SensitiveTextDetector(names: systemNames())
  for name in ["Emily O'Connor", "Maura O’Brien", "LEILA D’ÁVILA", "Thomas O'Shea"] {
    let line = "Hello \(name),"
    #expect(detector.regions(in: line).map { String(line[$0.range]) } == [name])
  }
  for value in [
    "CVC 123", "CVV2: 1234", "Security code: 123", "Código de segurança: 123", "Secret Code: 1234",
  ] {
    let hits = detector.regions(in: value)
    #expect(hits.map(\.category) == ["Secret"])
    #expect(hits.first?.range == value.startIndex..<value.endIndex)
  }
  for title in ["Secret Code", "Código de segurança", "Security Code", "CVV"] {
    #expect(detector.regions(in: title).isEmpty)
  }
}
