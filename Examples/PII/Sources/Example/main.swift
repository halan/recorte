import RecortePII

let text = "Nome: Ana Silva\nEmail: qa@example.org"
let detector = SensitiveTextDetector(useSystemNames: false)
let matches = detector.regions(in: text)
precondition(matches.map(\.category) == ["Full name", "Email"])

var masked = ""
var start = text.startIndex
for hit in matches {
  masked += text[start..<hit.range.lowerBound] + "[\(hit.category)]"
  start = hit.range.upperBound
}
masked += text[start...]
precondition(masked == "Nome: [Full name]\nEmail: [Email]")
print(masked)
