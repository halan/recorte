import Testing

// Check the actual mask spans, including UTF-16 offsets after emoji and combining marks.
private func checkLine(_ line: String, _ expected: [(String, String)]) {
  let hits = testDetector().regions(in: line)
  let actual = hits.map { "\($0.category) → \(line[$0.range])" }
  #expect(actual == expected.map { "\($0.0) → \($0.1)" }, "OCR: \(line)")
}

@Test func syntheticContactRows() {
  for name in [
    "Luísa D’Ávila", "Nara dos Reis", "Maël Dupré", "Zoë Quinn", "Anne-Marie Ng",
    "joana de faria", "LÉO M. NUNES", "Iris van der Meer",
  ] {
    for label in ["Nome completo:", "Patient =", "Cliente:", "Full name:"] {
      let row = "👤 \(label) \(name)"
      let person = ("Full name", name)
      checkLine(row, [person])
      checkLine(row + " CPF: 000.000.000-00", [person, ("CPF / CNPJ", "000.000.000-00")])
      checkLine(row + " Email: qa+1@example.org", [person, ("Email", "qa+1@example.org")])
      checkLine(row + " telefone: (11) 90000-0000", [person, ("Phone", "(11) 90000-0000")])
      checkLine(row + " enviou o recibo", [person])
    }
  }
}

@Test func syntheticMessages() {
  for name in ["Lívia da Silva", "Ava Smith", "Davi Souza", "Iara O’Neill"] {
    for prefix in ["Olá Dra. ", "Dear Mr. ", "Olá Dra ", "Dear Mr ", "Enviado por ", "👋 Hi ", "Pago por "] {
      checkLine(prefix + name + ",", [("Full name", name)])
    }
  }
}

@Test func syntheticNonPersonalRows() {
  for value in [
    "Não informado", "Não disponível", "Sem registro", "Not available",
    "Not provided", "John", "Nome Sobrenome", "Dados Pessoais",
  ] {
    checkLine("Nome: " + value, [])
  }
  for text in [
    "São José dos Campos", "Data de Nascimento", "Save Changes", "Order #00000000",
    "2026-12-19 14:25", "192.0.2.124", "Manual de Configurações",
  ] {
    checkLine(text, [])
  }
}

@Test func adjacentIdentifiers() {
  for id in ["000.000.000-00", "00.000.000/0000-00"] {
    for phone in ["2025550100", "11900000000", "(11) 90000-0000"] {
      checkLine("\(id) \(phone)", [("CPF / CNPJ", id), ("Phone", phone)])
      checkLine("\(phone) \(id)", [("Phone", phone), ("CPF / CNPJ", id)])
    }
  }
}

@Test func syntheticAuthorRows() {
  for name in ["Aline Macedo", "Enzo da Costa", "Heloísa Diniz", "Jean-Luc Leblanc", "Noah Kay", "zoë nash"] {
    for label in ["Autor", "Customer", "Paciente"] {
      let row = "\(label): \(name)"
      let person = ("Full name", name)
      checkLine(row + " sent a message", [person])
      checkLine(row + " CNPJ=00.000.000/0000-00", [person, ("CPF / CNPJ", "00.000.000/0000-00")])
      checkLine(row + " E-mail: abc@example.org", [person, ("Email", "abc@example.org")])
      checkLine(row + " Phone: +1 202 555 0110", [person, ("Phone", "+1 202 555 0110")])
      checkLine(row + " compartilhou uma foto", [person])
    }
  }
}
