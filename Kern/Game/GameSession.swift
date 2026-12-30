import Foundation
import KernCore
import MillerKit
import MillerSuite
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
    /// The record book this session writes to, and the defaults its daily
    /// snapshot lives in. Production uses the shared ones; tests inject
    /// throwaway instances so they never touch the player's real state.
    private let progress: Progress
    private let defaults: UserDefaults
    /// Wall-clock reader, injected so tests can drive the play clock without
    /// sleeping. Production always reads `Date.now`.
    private let now: @MainActor () -> Date
    /// The scored clock. It runs only while the player is playing — see
    /// `PlayClock` for why elapsed time is banked in segments instead of
    /// measured from a single start date.
    private var clock: PlayClock

    private(set) var found: [Found] = []
    private(set) var earnedPoints = 0
    private(set) var streak = 0
    /// Wheel: indexes into `board.wheel!.placements` already filled.
    private(set) var filledPlacements = Set<Int>()
    private(set) var finalScore: Int?
    /// Solved while the player was here, not a finished daily read back from disk. Never set by capture runs.
    private(set) var finishedNow = false
    private(set) var elapsedAtFinish: TimeInterval?
    private(set) var hintsRemaining = 3
    /// How many hints this session has spent — the wheel walks its unfilled slots with it.
    private var hintsUsed: Int { 3 - hintsRemaining }
    private(set) var hint: Hint?

    /// A revealed word, animated: the views trace the whole selectable word
    /// element by element. Same allowance for every player, so the
    /// leaderboard stays one game.
    struct Hint: Equatable {
        enum Target: Equatable {
            case chainPath([Int])
            /// The wheel nodes to trace AND the crossword slot the word fills.
            /// Spelling the word on the wheel alone never told a player where it
            /// went, so the hint read as unrelated to the puzzle above it.
            case wheelWord(nodes: [Int], placement: Int)
            case searchLine(row: Int, col: Int, dr: Int, dc: Int, length: Int)
        }
        let seq: Int
        let target: Target
    }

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
        bus: EventBus = .shared,
        progress: Progress = .shared,
        defaults: UserDefaults = .standard,
        now: @escaping @MainActor () -> Date = { .now }
    ) {
        self.mode = mode
        self.board = board
        self.world = board.world
        self.dictionary = dictionary
        self.isDaily = isDaily
        self.bus = bus
        self.progress = progress
        self.defaults = defaults
        self.now = now
        self.clock = PlayClock(startedAt: now())
        self.resonance = Resonance.load(board.world)
    }

    // MARK: - The clock

    /// Playing time so far — the ONE reading anything may score, show, or
    /// persist. Paused stretches are not in it.
    var elapsed: TimeInterval { clock.elapsed(at: now()) }

    /// Whether the pause screen should be up. A finished puzzle is never
    /// "paused": the completion card owns that screen.
    var isPaused: Bool { clock.isPaused && finalScore == nil }

    /// The player tapped Pause. This one only lifts when they tap Resume, so
    /// it survives a trip through the app switcher or out to the menu.
    func pause() {
        pause(for: .player)
    }

    func resume() {
        clock.resume(from: .player, at: now())
    }

    /// The board is no longer in front of the player: the app left `.active`,
    /// or the play screen was navigated away from. Lifts by itself the moment
    /// they are looking at it again — unless they also paused by hand.
    func setAway(_ away: Bool) {
        if away {
            pause(for: .away)
        } else {
            clock.resume(from: .away, at: now())
        }
    }

    private func pause(for reason: PlayClock.Reasons) {
        guard finalScore == nil else { return }
        clock.pause(for: reason, at: now())
        // Bank it now: a backgrounded game is the one most likely to be killed
        // before it writes again, and the snapshot is what its time survives in.
        saveSnapshot()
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
        progress.recordWord(word, tier: tier, world: world)
        bus.post(.wordFound(word: word, points: points, resonance: tier.map {
            $0 == .rare ? .rare : .common
        }))
        if streak > 1 { bus.post(.streakChanged(streak)) }
        saveSnapshot()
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

    // MARK: - Hints

    /// Wiggle a clue: the deterministic easiest unfound word's first element.
    /// Three per puzzle; no score penalty — the cap is the balance.
    func requestHint() {
        guard hintsRemaining > 0, finalScore == nil, let target = hintTarget() else { return }
        hintsRemaining -= 1
        saveSnapshot()
        let next = Hint(seq: (hint?.seq ?? 0) + 1, target: target)
        hint = next
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if self?.hint == next { self?.hint = nil }
        }
    }

    /// The dictionary's everyday-frequency gate, for assists that suggest.
    func isCommonWord(_ word: String) -> Bool { dictionary.isCommon(word) }

    private func hintTarget() -> Hint.Target? {
        let foundSet = Set(found.map(\.word))
        // Hints teach: prefer words a player will recognize (shortest, then
        // most common). Arcana only when nothing friendly remains.
        func easiest(_ words: some Sequence<String>) -> String? {
            let unfound = words.filter { !foundSet.contains($0) }
            let friendly = unfound.filter { dictionary.isCommon($0) }
            let pool = friendly.isEmpty ? unfound : friendly
            return pool.sorted {
                ($0.count, dictionary.commonRank(of: $0) ?? .max, $0)
                    < ($1.count, dictionary.commonRank(of: $1) ?? .max, $1)
            }.first
        }
        switch mode {
        case .chain:
            guard let chain = board.chain,
                  let word = easiest(chain.allWords),
                  let path = chain.path(for: word)
            else { return nil }
            return .chainPath(path)
        case .wheel:
            guard let wheel = board.wheel else { return nil }
            let unfilled = wheel.placements.enumerated()
                .filter { !filledPlacements.contains($0.offset) }
                .sorted { ($0.element.word.count, $0.element.word) < ($1.element.word.count, $1.element.word) }
            guard !unfilled.isEmpty else { return nil }
            // Shortest first teaches, but ALWAYS shortest-first meant every hint in a
            // session lit the same few wheel letters. Walk the remaining slots instead,
            // so a second hint shows a different word (and a different corner of the grid).
            let target = unfilled[min(hintsUsed, unfilled.count - 1)]
            // Spell the word through distinct wheel nodes (duplicates are
            // separate nodes; each may serve once).
            var used = Set<Int>()
            var nodes: [Int] = []
            for letter in target.element.word {
                guard let node = wheel.wheelLetters.indices.first(where: {
                    !used.contains($0) && wheel.wheelLetters[$0] == letter
                }) else { return nil }
                used.insert(node)
                nodes.append(node)
            }
            return .wheelWord(nodes: nodes, placement: target.offset)
        case .search:
            guard let search = board.search,
                  let word = easiest(search.placements.map(\.word)),
                  let placement = search.placements.first(where: { $0.word == word })
            else { return nil }
            return .searchLine(
                row: placement.row, col: placement.col,
                dr: placement.dr, dc: placement.dc, length: placement.word.count)
        }
    }

    /// Chain offers a cash-out; the other modes reach this via auto-complete.
    func finish() {
        guard finalScore == nil else { return }
        // Freeze the clock first, then read it once: the number that scores,
        // the number the record book keeps, and the number the card shows are
        // all this one.
        clock.stop(at: now())
        let elapsed = clock.elapsed(at: now())
        let score = Scoring.score(
            earnedPoints: earnedPoints, parPoints: parPoints,
            parWords: board.parWords, elapsed: elapsed)
        finalScore = score
        elapsedAtFinish = elapsed
        bus.post(.puzzleComplete(score: score))
        // Capture runs stage completions too; the record book is the player's.
        if !ScreenshotMode.isActive {
            progress.recordCompletion(
                mode: mode, world: world, score: score, quality: quality,
                elapsed: elapsed, isDaily: isDaily)
            PlansOffer.center.finishedSomething()
            ReviewAsk.rating.recordSignificantAction()
            finishedNow = true
        }
        saveSnapshot()
    }

    // MARK: - Mid-game persistence (dailies survive navigation AND relaunch)

    private struct Snapshot: Codable {
        var day: String
        var words: [String]
        var filled: [Int]
        var hints: Int
        var elapsed: TimeInterval
        var streak: Int
        var finalScore: Int?
    }

    private var storageKey: String? {
        // Capture runs stage real words on the real daily; persisting that
        // would mark the day played on whatever device captured it.
        guard isDaily, !ScreenshotMode.isActive else { return nil }
        return "kern.session.\(mode.rawValue)"
    }

    private func saveSnapshot() {
        guard let key = storageKey else { return }
        let snapshot = Snapshot(
            day: Progress.dayKey(now()),
            words: found.map(\.word),
            filled: Array(filledPlacements),
            hints: hintsRemaining,
            elapsed: elapsed,
            streak: streak,
            finalScore: finalScore)
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: key)
        }
    }

    /// Rehydrate today's in-progress daily, silently: no events, no Progress
    /// double-counting, every word re-verified against the board (a generator
    /// change mid-day discards the snapshot rather than corrupting state).
    static func restoreDaily(
        mode: GameMode, board: Daily.Board, dictionary: WordDictionary,
        progress: Progress = .shared,
        defaults: UserDefaults = .standard,
        now: @escaping @MainActor () -> Date = { .now }
    ) -> GameSession? {
        let key = "kern.session.\(mode.rawValue)"
        guard
            let data = defaults.data(forKey: key),
            let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
            snapshot.day == Progress.dayKey(now())
        else { return nil }

        let session = GameSession(
            mode: mode, board: board, dictionary: dictionary, isDaily: true,
            progress: progress, defaults: defaults, now: now)
        for word in snapshot.words {
            let isBonus: Bool
            switch mode {
            case .chain:
                guard board.chain?.isFindable(word) == true else { return nil }
                isBonus = false
            case .wheel:
                guard let wheel = board.wheel else { return nil }
                if wheel.placements.contains(where: { $0.word == word }) {
                    isBonus = false
                } else if wheel.bonusWords.contains(word) {
                    isBonus = true
                } else {
                    return nil
                }
            case .search:
                guard board.search?.placements.contains(where: { $0.word == word }) == true
                else { return nil }
                isBonus = false
            }
            let points = Scoring.points(forLength: word.count)
            session.found.append(Found(
                word: word, points: points,
                resonance: session.resonance.tier(of: word), isBonus: isBonus))
            session.earnedPoints += points
        }
        session.filledPlacements = Set(snapshot.filled)
        session.hintsRemaining = snapshot.hints
        session.streak = snapshot.streak
        // Banked time comes back as banked time. The hours between closing the
        // app and reopening it were never play, so they are not in the
        // snapshot and must not be invented here: the clock picks up from the
        // seconds already spent, running, because a restored board is one the
        // player is looking at.
        session.clock = PlayClock(played: snapshot.elapsed, startedAt: session.now())
        session.finalScore = snapshot.finalScore
        // A finished daily's snapshot froze at the solve; keep its time honest.
        if snapshot.finalScore != nil {
            session.clock.stop(at: session.now())
            session.elapsedAtFinish = snapshot.elapsed
        }
        return session
    }
}

/// What the last few free boards showed, per mode. Generation steers away
/// from it, so an hour of "Next puzzle" stops circling the same vocabulary —
/// and the anchor word a player just spelled doesn't come back four boards
/// later. Memory for this run only, and dailies never consult it, so the
/// shared daily board stays identical for everyone.
@MainActor
final class RecentWords {
    static let shared = RecentWords()
    /// Four boards back is what a player can still remember; deeper starts
    /// starving the smaller world vocabularies for no felt gain.
    static let depth = 4
    private var boards: [GameMode: [Set<String>]] = [:]

    func words(for mode: GameMode) -> Set<String> {
        (boards[mode] ?? []).reduce(into: Set<String>()) { $0.formUnion($1) }
    }

    func remember(_ words: Set<String>, for mode: GameMode) {
        var recent = boards[mode] ?? []
        recent.append(words)
        if recent.count > Self.depth { recent.removeFirst(recent.count - Self.depth) }
        boards[mode] = recent
    }
}

/// Live sessions for this run, keyed by route — backing out of a board and
/// returning must land on the same game, mid-thought.
@MainActor
final class SessionStore {
    static let shared = SessionStore()
    private var sessions: [String: GameSession] = [:]

    func session(for key: String) -> GameSession? { sessions[key] }
    func keep(_ session: GameSession, for key: String) { sessions[key] = session }
    func drop(_ key: String) { sessions[key] = nil }
}
