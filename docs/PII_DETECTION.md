# How Recorte detects personal information

[User guide](README.md) · [Review and correct suggestions](PRIVACY.md) · [Swift integration](PRIVACY.md#swift-library) · [Architecture](ARCHITECTURE.md)

Recorte looks for personally identifiable information (PII) and other sensitive values, including credentials. Each suggestion tells the reviewer what kind of value the detector found and which part of the original input to check. A detector can get the category right and still expose the first few characters. That is why the tests check the complete matched text.

This page describes the 0.33.3 implementation. All examples use invented data. The detector runs locally. A zero count is never proof that an image is safe to share.

## Follow one contact row

Suppose OCR returns this single line. The address uses a fullwidth at sign.

```text
Nome: Ana Silva o'neil＠example.org | CPF: 000.000.000-00
```

1. The detector makes a temporary copy with an ASCII at sign. It keeps a map to the original characters.
2. The email pattern recognizes the entire address, including the internal apostrophe. The formatted identifier pattern claims the CPF before the general number search runs.
3. The name field starts after `Nome:`. The detector recognizes the next word as the start of a mailbox and stops the name before it. Without this boundary, a name candidate could overlap the email and be discarded entirely.
4. The detector orders the matches by position and returns ranges in the original line. The app can apply personal rules before asking Vision for rectangles.

| Returned category | Original slice | Why it ends there |
| --- | --- | --- |
| Full name | `Ana Silva` | The following token starts an email address. |
| Email | `o'neil＠example.org` | The address ends before the space and vertical bar. The original at sign is preserved. |
| CPF / CNPJ | `000.000.000-00` | The format matches even though this is a dummy identifier. |

A user who ignores this exact email can still receive the name and CPF suggestions. Selecting a suggestion and applying a mask is a separate step.

## From screenshot to suggestion

```text
Screenshot
  ├─ Vision OCR → recognized lines → RecortePII → personal rules → text boxes
  ├─ Vision face detection ──────────────────────────────────────→ face boxes
  └─ Vision barcode detection ───────────────────────────────────→ code boxes
                                                                  ↓
                                                     Review selected regions
                                                                  ↓
                                                       Render copy or export
```

[VisionPrivacyScanner](../Sources/MacAdapters/Privacy/VisionPrivacyScanner.swift) runs three Vision requests independently. OCR requests US English and Brazilian Portuguese with language correction disabled. For each observation the scanner uses only the top candidate. A failed request sets the incomplete flag while other requests can still return findings. A missing candidate skips that observation. The flag cannot detect every recognition mistake.

For a text match the scanner asks the candidate for the bounding box of the original range. If unavailable, the whole observed line becomes the suggested area. Face and barcode observations supply their own boxes. The scanner converts normalized coordinates to image pixels, expands each side by the larger of four pixels or 12% of box height, rounds outward and clips to the image. Empty areas are discarded. Separate text spans can therefore produce overlapping rectangles.

The editor also uses [VisionMaskTargets](../Sources/MacAdapters/ImageEditing/VisionMaskTargets.swift) for manual snapping. It combines sensitive text ranges with ordinary word targets. The automatic scanner additionally applies saved rules and looks for faces and barcodes. Neither path identifies a person from their face.

## Text input and coordinates

[RecortePII](../Sources/RecortePII) accepts a Swift string through [SensitiveTextDetector.regions(in:)](../Sources/RecortePII/SensitiveTextDetector.swift). It returns ordered, non-overlapping `TextRegion` values containing a category and a half-open `Range<String.Index>`. There is no numeric confidence score. Create one detector per serial worker because the optional system tagger holds mutable state.

- **Lines.** Newline boundaries separate scans. A name on one line cannot consume the next line. For multiline input, the detector rebases each result on the original string using UTF-8 distances. Empty lines contribute no matches.
- **Matching copy.** [DetectionLine](../Sources/RecortePII/DetectionLine.swift) uses the original string directly when no conversion is needed. Otherwise it folds fullwidth ASCII punctuation, digits and letters from U+FF01 through U+FF5E by subtracting U+FEE0. It skips the 18 controls below only in the matching copy.
- **Original positions.** Foundation regular expressions use UTF-16 offsets. For each emitted UTF-16 unit the map stores the bounds of its original Swift character. The first and last units of a hit supply the two outer bounds. Internal skipped marks stay covered. Skipped marks between hits do not get attached to both. This also handles emoji before the match and accents represented by multiple scalars.

| Skipped code points | Purpose |
| --- | --- |
| U+00AD, U+FEFF | Soft hyphen and byte order mark |
| U+061C, U+200E–U+200F | Direction marks |
| U+200B–U+200D, U+2060 | Zero-width space, non-joiner, joiner and word joiner |
| U+202A–U+202E, U+2066–U+2069 | Directional embeddings, overrides, isolates and their terminators |

For example, in Swift `"qa@exa\u{200B}mple.org"` contains an invisible character inside the domain. Matching sees `qa@example.org`. Slicing with the returned range includes the invisible character. Always use the original unedited string for slicing. The [standalone example](../Examples/PII/Sources/Example/main.swift) builds a separate output string.

These transformations can join text that was meant to be separate. They do not fix arbitrary OCR substitutions, reconstruct visual reading order or convert lookalike letters across alphabets.

## Match precedence

The scanner processes these families in order within each line. An accepted match blocks later overlapping candidates. The final sort changes presentation order only. There is no general longest-match contest.

| Priority | Category | Evidence and trade-offs |
| --- | --- | --- |
| 1 | Secret | Labeled security codes such as CVV or CVC with 3–8 digits, credential labels in English or Portuguese, bearer values and selected token prefixes. A labeled passphrase may contain spaces. The suggestion can include the label and extend to the line end or a recognized next field after a separator. |
| 2 | Email | A mailbox, optional horizontal space around the at sign, and a dotted domain ending in at least two letters. Combining marks and internal apostrophes are supported. This is a recognition heuristic, not a deliverability check. |
| 3 | CPF / CNPJ | A formatted Brazilian individual or business identifier. The detector checks grouping and punctuation without verifying check digits. |
| 4 | Card number | A partially obscured card with masking characters and four visible final digits. An exposed leading group can also be included. |
| 5 | Phone, Card number or CPF / CNPJ | General number search in remaining gaps, with the decisions below. |
| 6 | Full name | Labeled fields, receipt payers and free text. An accepted name cannot overlap an earlier sensitive value. |

### Numbers and collision handling

The number search excludes recognized timestamps and previously accepted spans. The scanner sorts those blocked intervals and searches each remaining gap independently. This keeps the phone visible to the detector in `000.000.000-00 (11) 90000-0000`. A single greedy match spanning both fields would otherwise collide with the CPF and lose the phone.

The patterns try Brazilian and North American phone groups, common grouped card shapes, continuous runs of 7–19 digits and more loosely separated runs. After a candidate is found, the classifier uses the last alphabetic token in up to 18 preceding characters and applies these decisions in order.

1. Suppress values shorter than 13 digits after `pedido`, `order`, `protocolo` or `ticket`.
2. Prefer CPF / CNPJ after an explicit `cpf` or `cnpj` label.
3. Skip date and IPv4-shaped values.
4. Treat a plus sign or opening parenthesis as phone evidence.
5. Classify 13–19 digits as a card, except a 13-digit Brazilian mobile pattern starting with 55 and a 9 after the area code. Other accepted lengths default to phone.

The category can be wrong even when the whole value is covered. For example, an unlabeled 11-digit CPF can look like a phone. A long order number can resemble a card.

## How a name qualifies

[PersonalNameDetector](../Sources/RecortePII/PersonalNameDetector.swift) tries labeled fields first, then `Pago por` or `Paid by`, then general candidates. The field pattern accepts lowercase names. General candidates normally start with uppercase letters and can include initials, hyphens, apostrophes and surname particles such as `da`, `dos` and `van der`. The sequence allows up to eight main words. Recognized labels, mailbox starts and selected message verbs bound the candidate.

The detector removes up to two leading context words such as a greeting and title. It trims the stray R when OCR joins a payer to a Brazilian currency column. In `Ana e João Silva`, the right side qualifies as a name and the left can share the surname. The two suggestions exclude the conjunction.

For an ordinary candidate, the following checks run in order.

1. Split on whitespace, numbers and supported hyphens. Fold case and accents for comparison, strip nonletters and disregard particles when counting content words. Require at least two content words and a final content word longer than one letter.
2. Reject known interface words and missing-value phrases such as `Não informado` and `Not provided`. A qualifying field or payer can now be accepted.
3. For unlabeled text, reject selected place prefixes, then accept known surname clues or supported O’ and D’ surname shapes.
4. For four or more content words, accept if the system recognizes both the first and last pairs as complete personal names. Otherwise reject a complete place or organization tag on the original candidate, then look for a multiword personal name in the cleaned candidate.

[SystemNameTagger](../Sources/RecortePII/SystemNameTagger.swift) uses Apple's Natural Language name tags with English selected. Portuguese labels, particles and surname rules run independently. With `SensitiveTextDetector(useSystemNames: false)`, model checks always return false. This makes rule tests reproducible. Uncommon names and standalone first names can still be missed.

## Personal rules and rescans

[PrivacyRules](../Sources/Privacy/Rules/PrivacyRules.swift) runs after automatic text detection. A standalone library consumer receives the automatic matches only.

| Input | Representation used for matching saved rules |
| --- | --- |
| Recognized credential | The exact original text, including case and trailing punctuation. The matching copy is used only to decide whether this is a credential. |
| Number with supported separators | Digits in order, plus a numeric flag and length. |
| Other text | Collapsed whitespace, first through last word, lowercased and canonically composed, plus token count. |

A rule records a keyed HMAC-SHA256 digest, length and numeric flag together with its action, category and optional label. The [preferences repository](../Sources/MacAdapters/Privacy/PreferencesRuleRepository.swift) saves the rule set and its key in local preferences. Labels are stored as entered. Avoid putting sensitive values in labels. The rule format is separate from [copies retained by the app](PRIVACY.md#where-copies-can-remain).

**Ignore** filters a matching automatic signature. **Always mask** also searches token windows of the saved lengths, including formatted numeric sequences. It can add a `Custom text` suggestion for a previously missed phrase. It skips a new range already fully covered by another match. A rule does not train or update the name model.

On [rescan](../Sources/Privacy/Review/PrivacyScanning.swift), the app pairs old and new findings once each by category, signature and geometry. Identical boxes match directly. Signed findings can tolerate up to two pixels of rounding on each edge. Matched findings keep their previous identity and selection, except forced mask rules reselect them. Manual regions survive the rescan.

## Testing and interpreting failures

Run the commands from the repository root on macOS.

```sh
zsh unit.sh --filter PrivacyTests
zsh unit.sh
swift run --package-path Examples/PII Example
```

| Fixture | What it checks |
| --- | --- |
| [Contact corpus](../Tests/PrivacyTests/PIICorpusTests.swift) | 305 combinations of names, field boundaries, messages, missing values and adjacent identifiers. |
| [Adversarial cases](../Tests/PrivacyTests/AdversarialPIITests.swift) | Inserts 18 controls at 101 internal positions across seven values. Adds fullwidth fields, adjacent mailboxes, mixed Unicode rows, surrounding quotes and benign controls. Also checks credential exceptions. |
| [Public API](../Tests/PrivacyTests/PublicDetectorTests.swift) | Original indices across emoji, blank lines, CRLF and Unicode line separators in both modes. |
| [Rules](../Tests/PrivacyTests/PrivacyRulesTests.swift) and [review](../Tests/PrivacyTests/ReviewTests.swift) | Exception persistence, matching and review behavior. |
| [System integration](../Tests/MacAdaptersTests/NameAndNumberDetectionTests.swift) | Names with the local model, grouped values, partial cards and false positives. |

During the 0.33.3 review, the 1,867 adversarial lines were replayed with and without the system model. Each mode went from 1,848 mismatches to zero. The regular adversarial suite uses rules alone. The corpus deliberately concentrates on known failures. These counts cannot estimate accuracy on ordinary screenshots.

To investigate a miss, first compare the synthetic image with the OCR candidate. If the text is wrong or absent, inspect recognition. If the text is correct, compare the detector's category and exact slice before applying personal rules. If the slice is correct, check the Vision rectangle, selected effect and final exported pixels. A passing text test cannot establish that a mask covers every pixel.
