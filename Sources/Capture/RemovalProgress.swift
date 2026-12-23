import Foundation

package struct RemovalProgress {
  package struct Sample: Equatable {
    let rows: Int
    let containsRecorte: Bool
    let depth: CGFloat

    package init(rows: Int, containsRecorte: Bool, depth: CGFloat) {
      self.rows = rows
      self.containsRecorte = containsRecorte
      self.depth = depth
    }
  }
  package init() {}
  package var watching: Bool { !manual && !adding }
  package private(set) var adding = false
  private var previous: Sample?
  private var candidate: Sample?
  private var manual = false

  package mutating func toggleStep() {
    manual = true
    adding.toggle()
  }

  package mutating func update(_ sample: Sample?) {
    guard watching else { return }
    guard let sample else { candidate = nil; return }
    if sample.containsRecorte {
      previous = sample
      candidate = nil
      return
    }
    // Require the disappearance of one full row and two stable readings.
    // Also skip the recovery hint if initially absent on two complete scans.
    if sample.rows == 0 && previous == nil { candidate = nil; return }
    if let previous, previous.rows != sample.rows + 1 || abs(previous.depth - sample.depth - 40) > 2 {
      candidate = nil
      return
    }
    if candidate == sample { adding = true }
    candidate = sample
  }
}
