import Foundation
import KernCore
import SwiftUI

/// The one authority on play state and scoring. Mode UIs translate gestures
/// into candidate words and call `submit`; everything the submit decides —
/// points, resonance, completion, the final score — happens here so the
/// fairness formula has exactly one home. UI layers render; they never score.
@MainActor
@Observable
final class GameSession {
    enum SubmitOutcome: Equatable {
        case accepted(points: Int, resonance: Resonance.Tier?, isBonus: Bool)
        case duplicate
        case notAWord
        case notOnBoard
        case tooShort
    }

    struct Found: Identifiable, Equatable {
        var id: String { word }
        let word: String
        let points: Int
        let resonance: Resonance.Tier?
        let isBonus: Bool
    }

    let mode: GameMode
    let board: Daily.Board
    let world: WorldID
    let isDaily: Bool

    private let dictionary: WordDictionary
    private let resonance: Resonance
    private let bus: EventBus
    private let started = Date.now

    private(set) var found: [Found] = []
    private(set) var earnedPoints = 0
    private(set) var streak = 0
    /// Wheel: indexes into `board.wheel!.placements` already filled.
    private(set) var filledPlacements = Set<Int>()
    private(set) var finalScore: Int?

    var parPoints: Int { board.parPoints }
    var isComplete: Bool { finalScore != nil }
    var quality: Double {
        parPoints > 0 ? min(1, Double(earnedPoints) / Double(parPoints)) : 0
    }

    init(
        mode: GameMode,
        board: Daily.Board,
        dictionary: WordDictionary,
        isDaily: Bool = true,
        bus: EventBus = .shared
    ) {
        self.mode = mode
        self.board = board
        self.world = board.world
        self.dictionary = dictionary
        self.isDaily = isDaily
        self.bus = bus
        self.resonance = Resonance.load(board.world)
    }

    // MARK: - Submission

    @discardableResult
    func submit(_ raw: String) -> SubmitOutcome {
        guard finalScore == nil else { return .notOnBoard }
        let word = raw.lowercased()
        guard word.count >= 3 else { return reject(.tooShort) }
        guard !found.contains(where: { $0.word == word }) else { return reject(.duplicate) }

        let outcome: SubmitOutcome
        switch mode {
        case .chain: outcome = submitChain(word)
        case .wheel: outcome = submitWheel(word)
        case .search: outcome = submitSearch(word)
        }
        if case .accepted(let points, let tier, let isBonus) = outcome {
            accept(word: word, points: points, tier: tier, isBonus: isBonus)
        } else {
            _ = reject(outcome)
        }
        return outcome
    }

    private func submitChain(_ word: String) -> SubmitOutcome {
        guard let chain = board.chain else { return .notOnBoard }
        guard chain.isFindable(word) else {
            return dictionary.contains(word) ? .notOnBoard : .notAWord
        }
        return .accepted(points: Scoring.points(forLength: word.count),
                         resonance: resonance.tier(of: word), isBonus: false)
    }

    private func submitWheel(_ word: String) -> SubmitOutcome {
        guard let wheel = board.wheel else { return .notOnBoard }
        if let index = wheel.placements.firstIndex(where: { $0.word == word }) {
            filledPlacements.insert(index)
            return .accepted(points: Scoring.points(forLength: word.count),
                             resonance: resonance.tier(of: word), isBonus: false)
        }
        if wheel.bonusWords.contains(word) {
            return .accepted(points: Scoring.points(forLength: word.count),
                             resonance: resonance.tier(of: word), isBonus: true)
        }
        return dictionary.contains(word) ? .notOnBoard : .notAWord
    }

    private func submitSearch(_ word: String) -> SubmitOutcome {
        guard let search = board.search else { return .notOnBoard }
        guard search.placements.contains(where: { $0.word == word }) else {
            return .notOnBoard
        }
        return .accepted(points: Scoring.points(forLength: word.count),
                         resonance: resonance.tier(of: word), isBonus: false)
    }

    private func accept(word: String, points: Int, tier: Resonance.Tier?, isBonus: Bool) {
        found.append(Found(word: word, points: points, resonance: tier, isBonus: isBonus))
        earnedPoints += points
        streak += 1
        Progress.shared.recordWord(word, tier: tier, world: world)
        bus.post(.wordFound(word: word, points: points, resonance: tier.map {
            $0 == .rare ? .rare : .common
        }))
        if streak > 1 { bus.post(.streakChanged(streak)) }
        if autoCompletes { finish() }
    }

    private func reject(_ outcome: SubmitOutcome) -> SubmitOutcome {
        if outcome != .duplicate { streak = 0 }
        bus.post(.wordRejected)
        return outcome
    }

    /// Wheel completes when the crossword fills; Search when every hidden word
    /// is found; Chain when quality reaches 1.0 (par is a reachable top-set).
    private var autoCompletes: Bool {
        switch mode {
        case .wheel:
            guard let wheel = board.wheel else { return false }
            return filledPlacements.count == wheel.placements.count
        case .search:
            guard let search = board.search else { return false }
            let foundSet = Set(found.map(\.word))
            return search.placements.allSatisfy { foundSet.contains($0.word) }
        case .chain:
            return earnedPoints >= parPoints && parPoints > 0
        }
    }

    /// Chain offers a cash-out; the other modes reach this via auto-complete.
    func finish() {
        guard finalScore == nil else { return }
        let elapsed = Date.now.timeIntervalSince(started)
        let score = Scoring.score(
            earnedPoints: earnedPoints, parPoints: parPoints, elapsed: elapsed)
        finalScore = score
        bus.post(.puzzleComplete(score: score))
        Progress.shared.recordCompletion(
            mode: mode, world: world, score: score, quality: quality, isDaily: isDaily)
    }
}
