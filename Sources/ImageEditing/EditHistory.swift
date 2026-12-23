/// Each checkpoint is the state immediately before a user edit.
package struct EditHistory<State> {
  private let limit: Int
  private let costLimit: Int
  private let resources: (State) -> [ObjectIdentifier: Int]
  private var undoStack = [State]()
  private var redoStack = [State]()

  package var canUndo: Bool { !undoStack.isEmpty }
  package var canRedo: Bool { !redoStack.isEmpty }

  package init(
    limit: Int = 60, costLimit: Int = .max,
    resources: @escaping (State) -> [ObjectIdentifier: Int] = { _ in [:] }
  ) {
    precondition(limit > 0 && costLimit > 0)
    self.costLimit = costLimit
    self.resources = resources
    self.limit = limit
  }

  // Count shared raster identities once. Keep the nearest step even for
  // documents that alone exceed the soft budget.
  private func trim(_ stack: inout [State], sharing other: [State] = []) {
    guard costLimit < .max, stack.count > 1 else { return }
    var seen = Set<ObjectIdentifier>()
    var left = costLimit
    func account(_ state: State) {
      for (key, bytes) in resources(state) where seen.insert(key).inserted {
        left -= min(max(0, bytes), max(left, 0) + 1)
      }
    }
    other.forEach(account)
    for i in stack.indices.reversed() {
      account(stack[i])
      if left < 0 {
        stack.removeFirst(min(i + 1, stack.count - 1))
        break
      }
    }
  }

  package mutating func checkpoint(_ current: State) {
    if undoStack.count == limit { undoStack.removeFirst() }
    undoStack.append(current)
    redoStack.removeAll()
    trim(&undoStack)
  }

  package mutating func undo(_ current: State) -> State? {
    guard let previous = undoStack.popLast() else { return nil }
    redoStack.append(current)
    trim(&redoStack, sharing: undoStack)
    return previous
  }

  package mutating func redo(_ current: State) -> State? {
    guard let next = redoStack.popLast() else { return nil }
    undoStack.append(current)
    trim(&undoStack, sharing: redoStack)
    return next
  }
}
