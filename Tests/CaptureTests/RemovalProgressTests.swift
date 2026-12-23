import Capture
import Testing

@Test func incompleteReadResetsRemovalConfirmation() {
  var progress = RemovalProgress()
  let after = RemovalProgress.Sample(rows: 1, containsRecorte: false, depth: 167)
  progress.update(.init(rows: 2, containsRecorte: true, depth: 207))
  progress.update(after)
  progress.update(nil)
  progress.update(after)
  #expect(progress.watching && !progress.adding)
  progress.update(after)
  #expect(progress.adding && !progress.watching)
  progress.toggleStep()
  progress.update(after)
  #expect(!progress.adding && !progress.watching)
}
