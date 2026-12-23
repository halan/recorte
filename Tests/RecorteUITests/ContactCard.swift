#if DEBUG
  import AppKit

  @MainActor
  func contactCard() -> NSImage {
    // Synthetic contact card with unrelated fields. No desktop contents or real profiles.
    let sample = NSImage(size: CGSize(width: 740, height: 534))
    sample.lockFocus()
    NSColor.white.setFill()
    CGRect(origin: .zero, size: sample.size).fill()
    let ink = NSColor(srgbRed: 0.1, green: 0.15, blue: 0.28, alpha: 1)
    let muted = NSColor(srgbRed: 0.33, green: 0.38, blue: 0.48, alpha: 1)
    let accent = NSColor(srgbRed: 0.29, green: 0.24, blue: 0.85, alpha: 1)
    func sampleText(
      _ text: String, x: Int, y: Int, size: CGFloat, color: NSColor,
      weight: NSFont.Weight = .regular
    ) {
      (text as NSString).draw(
        at: CGPoint(x: x, y: y),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
        ])
    }
    accent.setFill()
    NSBezierPath(
      roundedRect: CGRect(x: 44, y: 434, width: 56, height: 56), xRadius: 14, yRadius: 14
    ).fill()
    sampleText("S", x: 61, y: 443, size: 31, color: .white, weight: .bold)
    sampleText("Sample workspace", x: 120, y: 454, size: 30, color: ink, weight: .bold)
    sampleText("Account details", x: 121, y: 430, size: 18, color: muted)
    let rows = [
      ("Owner", "Ana Luísa de Almeida"), ("Reviewer", "Mary Jane Watson"),
      ("Email", "demo@example.org"), ("Phone", "+1 (202) 555-0123"),
      ("Card", "4111 1111 1111 1111"), ("Plan", "Standard"),
    ]
    for (index, row) in rows.enumerated() {
      let y = 352 - index * 61
      NSColor(white: 0.91, alpha: 1).setFill()
      CGRect(x: 44, y: y + 44, width: 652, height: 1).fill()
      sampleText(row.0, x: 46, y: y, size: 21, color: muted)
      sampleText(row.1, x: 284, y: y, size: 24, color: ink, weight: .medium)
    }
    sample.unlockFocus()
    return sample
  }
#endif
