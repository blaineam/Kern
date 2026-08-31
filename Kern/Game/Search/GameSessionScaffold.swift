import KernCore
import SwiftUI

// TEMPORARY SCAFFOLD — DELETE THIS WHOLE FILE WHEN THE REAL SESSION LAYER
// LANDS. `Kern/Game/GameSession.swift` and `Kern/Game/GameEvents.swift` are
// being built in a parallel worktree and do not exist in this one yet, but
// SearchPlayView (and this worktree's mandatory green build) need the types.
// This file mirrors the agreed API contract exactly — `session.board.search`,
// `submit(_:)` with a `.notOnBoard` case, `found`, `finalScore`, and
// `EventBus.shared.post(.selectionChanged(length:))` — and nothing more, so
// deleting it in favor of the real files is a clean drop-in swap.

/// Gameplay events the world layers (music, particles, flourishes) listen to.
enum GameEvent: Sendable {
    case selectionChanged(length: Int)
}

/// Tiny synchronous main-actor event fan-out.
@MainActor
final class EventBus {
    static let shared = EventBus()

    private var observers: [UUID: (GameEvent) -> Void] = [:]

    @discardableResult
    func observe(_ handler: @escaping (GameEvent) -> Void) -> UUID {
        let id = UUID()
        observers[id] = handler
        return id
    }

    func removeObserver(_ id: UUID) {
        observers[id] = nil
    }

    func post(_ event: GameEvent) {
        for handler in observers.values { handler(event) }
    }
}

/// One play-through of one daily board: found words and the final fair score.
@MainActor
@Observable
final class GameSession {
    enum SubmitOutcome: Equatable, Sendable {
        case accepted(points: Int)
        case alreadyFound
        case notOnBoard
    }

    let board: Daily.Board
    private(set) var found: Set<String> = []
    private(set) var finalScore: Int?

    private let startedAt = Date.now

    init(board: Daily.Board) {
        self.board = board
    }

    @discardableResult
    func submit(_ word: String) -> SubmitOutcome {
        guard finalScore == nil, let search = board.search else { return .notOnBoard }
        let candidate = word.lowercased()
        guard search.placements.contains(where: { $0.word == candidate }) else {
            return .notOnBoard
        }
        guard !found.contains(candidate) else { return .alreadyFound }
        found.insert(candidate)
        if Set(search.placements.map(\.word)).isSubset(of: found) {
            let earned = found.reduce(0) { $0 + Scoring.points(forLength: $1.count) }
            finalScore = Scoring.score(
                earnedPoints: earned, parPoints: board.parPoints,
                elapsed: Date.now.timeIntervalSince(startedAt))
        }
        return .accepted(points: Scoring.points(forLength: candidate.count))
    }
}
