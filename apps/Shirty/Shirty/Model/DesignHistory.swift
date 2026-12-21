import Foundation

/// Undo/redo for design edits. Rapid changes (dragging, slider scrubbing) arrive as
/// many tiny edits, so edits within `coalesceWindow` of the previous one share a single undo step.
struct DesignHistory {
    private(set) var undoStack: [Design] = []
    private(set) var redoStack: [Design] = []
    private var lastRecorded = Date.distantPast
    var coalesceWindow: TimeInterval = 0.7
    var limit = 50

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// Call after each user edit with the design as it was *before* the edit.
    mutating func record(previous: Design, at date: Date = Date()) {
        defer { lastRecorded = date }
        guard date.timeIntervalSince(lastRecorded) > coalesceWindow else { return }
        undoStack.append(previous)
        if undoStack.count > limit { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    mutating func undo(current: Design) -> Design? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        lastRecorded = .distantPast
        return previous
    }

    mutating func redo(current: Design) -> Design? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        lastRecorded = .distantPast
        return next
    }
}
