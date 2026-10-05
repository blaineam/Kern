import Foundation
import KernCore
import Testing
@testable import Kern

/// GameSession is the one place scoring happens. These walk each mode's
/// submit table outcome by outcome, plus completion, cash-out and hints.
@MainActor
private func dictionaryWord(notIn excluded: Set<String>, minLength: Int = 3) throws -> String {
    let dictionary = Fixtures.dictionary
    let candidates = ["house", "water", "people", "garden", "pencil", "monkey", "jacket",
                      "window", "basket", "tunnel", "violin", "planet", "hammer", "zebra"]
    return try #require(candidates.first {
        $0.count >= minLength && dictionary.contains($0) && !excluded.contains($0)
    }, "no fixture word is outside this board")
}

private let gibberish = "qzxvk"

// MARK: - Chain

@Suite @MainActor struct GameSessionChainTests {
    private func setUp(seed: UInt64 = 7) throws -> (Harness, GameSession, ChainPuzzle) {
        let h = Harness()
        let board = Daily.freeBoard(mode: .chain, world: .ocean, seed: seed, dictionary: Fixtures.dictionary)
        let chain = try #require(board.chain)
        return (h, h.session(.chain, board: board, dictionary: Fixtures.dictionary), chain)
    }

    private func shortest(_ chain: ChainPuzzle, _ n: Int) -> [String] {
        Array(chain.allWords.sorted { ($0.count, $0) < ($1.count, $1) }.prefix(n))
    }

    @Test func everyOutcomeOfTheSubmitTable() throws {
        let (h, session, chain) = try setUp()
        #expect(!Fixtures.dictionary.contains(gibberish))
        let word = try #require(shortest(chain, 1).first)
        let offBoard = try dictionaryWord(notIn: chain.allWords)

        #expect(session.submit("at") == .tooShort)
        #expect(session.submit(gibberish) == .notAWord)
        #expect(session.submit(offBoard) == .notOnBoard)
        let outcome = session.submit(word.uppercased())   // case-insensitive
        #expect(outcome == .accepted(
            points: Scoring.points(forLength: word.count),
            resonance: Resonance.load(.ocean).tier(of: word), isBonus: false))
        #expect(session.submit(word) == .duplicate)

        #expect(session.found.map(\.word) == [word])
        #expect(session.earnedPoints == Scoring.points(forLength: word.count))
        #expect(h.progress.lifetimeWords == 1, "only the accepted word reaches the record book")
    }

    @Test func streakGrowsOnFindsSurvivesDuplicatesAndResetsOnMisses() throws {
        let (h, session, chain) = try setUp()
        let words = shortest(chain, 3)
        session.submit(words[0])
        session.submit(words[1])
        #expect(session.streak == 2)
        #expect(h.bus.posted?.event == .streakChanged(2))

        session.submit(words[1])          // duplicate: no penalty
        #expect(session.streak == 2)
        #expect(h.bus.posted?.event == .wordRejected)

        session.submit(gibberish)
        #expect(session.streak == 0)
        session.submit(words[2])
        #expect(session.streak == 1)
        let tier = Resonance.load(.ocean).tier(of: words[2])
        #expect(h.bus.posted?.event == .wordFound(
            word: words[2], points: Scoring.points(forLength: words[2].count),
            resonance: tier.map { $0 == .rare ? .rare : .common }))
    }

    @Test func reachingParAutoCompletesExactlyThere() throws {
        let (h, session, chain) = try setUp(seed: 19)
        // Longest first: par is reachable well before the board runs dry.
        let words = chain.allWords.sorted { ($0.count, $0) > ($1.count, $1) }
        var submitted = 0
        for word in words {
            #expect(!session.isComplete, "completed before par at \(session.earnedPoints)")
            session.submit(word)
            submitted += 1
            if session.earnedPoints >= session.parPoints { break }
        }
        #expect(session.earnedPoints >= session.parPoints)
        #expect(session.isComplete)
        #expect(session.quality == 1)
        let score = try #require(session.finalScore)
        #expect(score >= Scoring.qualityMax, "a full solve banks the whole quality half")
        #expect(h.bus.posted?.event == .puzzleComplete(score: score))
        #expect(h.progress.isUnlocked(.fullBleed))
        #expect(h.progress.bestScore(mode: .chain) == score)
        #expect(submitted < words.count)
    }

    @Test func cashOutScoresWithTheFairnessFormula() throws {
        let (h, session, chain) = try setUp()
        let words = shortest(chain, 3)
        for word in words {
            h.clock.advance(7)
            session.submit(word)
        }
        h.clock.advance(4)
        session.finish()

        let expected = Scoring.score(
            earnedPoints: session.earnedPoints, parPoints: chain.parPoints,
            parWords: chain.parWords, elapsed: 25)
        #expect(session.finalScore == expected)
        #expect(session.elapsedAtFinish == 25)
        #expect(session.quality < 1)
        #expect(!h.progress.isUnlocked(.fullBleed))
        #expect(h.progress.bestTime(mode: .chain) == nil, "a cash-out is not a timed record")
        #expect(h.progress.lifetimeEms == expected)

        // A finished puzzle rejects everything, and finishing again is a no-op.
        let more = try #require(chain.allWords.subtracting(words).first)
        #expect(session.submit(more) == .notOnBoard)
        #expect(session.found.count == 3)
        h.clock.advance(100)
        session.finish()
        #expect(session.finalScore == expected)
        #expect(h.progress.lifetimeEms == expected, "finishing twice must not record twice")
    }

    @Test func hintsAreRealPathsForTheEasiestUnfoundWord() throws {
        let (_, session, chain) = try setUp()
        session.requestHint()
        guard case .chainPath(let first) = try #require(session.hint).target else {
            Issue.record("chain hint must be a path"); return
        }
        let firstWord = first.map { ChainPuzzle.spelled(chain.letters[$0]) }.joined()
        #expect(chain.isFindable(firstWord), "hint path spells \(firstWord), not a board word")
        for (a, b) in zip(first, first.dropFirst()) {
            #expect(ChainDragModel.adjacent(a, b, size: chain.size))
        }

        // Once found, the hint moves on to something else.
        session.submit(firstWord)
        session.requestHint()
        guard case .chainPath(let second) = try #require(session.hint).target else {
            Issue.record("chain hint must be a path"); return
        }
        let secondWord = second.map { ChainPuzzle.spelled(chain.letters[$0]) }.joined()
        #expect(secondWord != firstWord)
        #expect(session.hint?.seq == 2)
    }

    @Test func noHintsOnceFinished() throws {
        let (_, session, _) = try setUp()
        session.finish()
        session.requestHint()
        #expect(session.hint == nil)
        #expect(session.hintsRemaining == 3)
    }
}

// MARK: - Wheel

@Suite @MainActor struct GameSessionWheelTests {
    private func setUp(seed: UInt64 = 5) throws -> (Harness, GameSession, WheelPuzzle) {
        let h = Harness()
        let board = Daily.freeBoard(mode: .wheel, world: .forest, seed: seed, dictionary: Fixtures.dictionary)
        let wheel = try #require(board.wheel)
        return (h, h.session(.wheel, board: board, dictionary: Fixtures.dictionary), wheel)
    }

    @Test func aGridWordFillsItsSlot() throws {
        let (_, session, wheel) = try setUp()
        let index = wheel.placements.count - 1
        let word = wheel.placements[index].word
        let outcome = session.submit(word)
        #expect(outcome == .accepted(
            points: Scoring.points(forLength: word.count),
            resonance: Resonance.load(.forest).tier(of: word), isBonus: false))
        #expect(session.filledPlacements == [index])
        #expect(session.found.first?.isBonus == false)
    }

    @Test func anExtraWheelWordIsABonusAndFillsNothing() throws {
        let (_, session, wheel) = try setUp()
        let grid = Set(wheel.placements.map(\.word))
        let bonus = try #require(wheel.bonusWords.subtracting(grid).sorted().first,
                                 "this board offers no bonus words")
        guard case .accepted(_, _, let isBonus) = session.submit(bonus) else {
            Issue.record("bonus word \(bonus) rejected"); return
        }
        #expect(isBonus)
        #expect(session.filledPlacements.isEmpty)
        #expect(session.earnedPoints == Scoring.points(forLength: bonus.count))
    }

    @Test func rejections() throws {
        let (_, session, wheel) = try setUp()
        let known = Set(wheel.placements.map(\.word)).union(wheel.bonusWords)
        let offWheel = try dictionaryWord(notIn: known)
        #expect(session.submit(offWheel) == .notOnBoard)
        #expect(session.submit(gibberish) == .notAWord)
        #expect(session.submit("no") == .tooShort)
        let word = wheel.placements[0].word
        session.submit(word)
        #expect(session.submit(word) == .duplicate)
        #expect(session.found.count == 1)
    }

    @Test func fillingTheGridCompletesAndFreezesTheBoard() throws {
        let (h, session, wheel) = try setUp()
        for (i, placement) in wheel.placements.enumerated() {
            #expect(!session.isComplete)
            h.clock.advance(5)
            session.submit(placement.word)
            #expect(session.filledPlacements.count == i + 1)
        }
        let score = try #require(session.finalScore)
        #expect(session.quality == 1)
        #expect(score == Scoring.score(
            earnedPoints: session.earnedPoints, parPoints: wheel.parPoints,
            parWords: wheel.parWords, elapsed: Double(wheel.placements.count) * 5))
        let bonus = wheel.bonusWords.subtracting(wheel.placements.map(\.word)).first
        if let bonus { #expect(session.submit(bonus) == .notOnBoard) }
    }

    @Test func hintsWalkDifferentUnfilledSlotsAndSpellThemOnTheWheel() throws {
        let (_, session, wheel) = try setUp()
        try #require(wheel.placements.count >= 3)
        // Fill one slot first: hints must never point at it.
        session.submit(wheel.placements[0].word)

        var slots: [Int] = []
        for _ in 0..<3 {
            session.requestHint()
            guard case .wheelWord(let nodes, let placement) = try #require(session.hint).target else {
                Issue.record("wheel hint must be a wheelWord"); return
            }
            #expect(placement != 0, "hinted an already-filled slot")
            #expect(Set(nodes).count == nodes.count, "a wheel node may serve once per word")
            #expect(nodes.allSatisfy { wheel.wheelLetters.indices.contains($0) })
            #expect(String(nodes.map { wheel.wheelLetters[$0] }) == wheel.placements[placement].word)
            slots.append(placement)
        }
        #expect(Set(slots).count == slots.count, "three hints lit the same slot: \(slots)")
        #expect(session.hintsRemaining == 0)
    }
}

// MARK: - Search

@Suite @MainActor struct GameSessionSearchTests {
    private func setUp(seed: UInt64 = 3) throws -> (Harness, GameSession, SearchPuzzle) {
        let h = Harness()
        let board = Daily.freeBoard(mode: .search, world: .library, seed: seed, dictionary: Fixtures.dictionary)
        let search = try #require(board.search)
        return (h, h.session(.search, board: board, dictionary: Fixtures.dictionary), search)
    }

    private func spell(_ search: SearchPuzzle, row: Int, col: Int, dr: Int, dc: Int, length: Int) -> String? {
        var out = ""
        for k in 0..<length {
            let r = row + dr * k, c = col + dc * k
            guard (0..<search.size).contains(r), (0..<search.size).contains(c) else { return nil }
            out.append(search.letters[r * search.size + c])
        }
        return out
    }

    @Test func placementsReallyAreInTheGrid() throws {
        let (_, _, search) = try setUp()
        for p in search.placements {
            #expect(spell(search, row: p.row, col: p.col, dr: p.dr, dc: p.dc, length: p.word.count) == p.word)
        }
    }

    @Test func hiddenWordsScoreAndOthersDoNot() throws {
        let (_, session, search) = try setUp()
        let hidden = Set(search.placements.map(\.word))
        let word = search.placements[0].word
        #expect(session.submit(word) == .accepted(
            points: Scoring.points(forLength: word.count),
            resonance: Resonance.load(.library).tier(of: word), isBonus: false))
        #expect(session.submit(try dictionaryWord(notIn: hidden)) == .notOnBoard,
                "a real word that is not one of the hidden words must not score")
        #expect(session.submit(word) == .duplicate)
        #expect(session.found.count == 1)
    }

    @Test func findingEveryHiddenWordCompletes() throws {
        let (h, session, search) = try setUp()
        for p in search.placements.dropLast() { session.submit(p.word) }
        #expect(!session.isComplete)
        session.submit(search.placements.last!.word)
        #expect(session.isComplete)
        #expect(session.quality == 1)
        #expect(h.bus.posted?.event == .puzzleComplete(score: session.finalScore!))
    }

    @Test func searchHintsTraceAnUnfoundHiddenWordInsideTheGrid() throws {
        let (_, session, search) = try setUp()
        var hinted: [String] = []
        for _ in 0..<3 {
            session.requestHint()
            guard case .searchLine(let row, let col, let dr, let dc, let length) =
                    try #require(session.hint).target else {
                Issue.record("search hint must be a line"); return
            }
            let word = try #require(spell(search, row: row, col: col, dr: dr, dc: dc, length: length),
                                    "hint line leaves the grid")
            #expect(search.placements.contains { $0.word == word })
            #expect(!session.found.contains { $0.word == word }, "hinted a found word")
            hinted.append(word)
            session.submit(word)   // find it, so the next hint must move on
        }
        #expect(Set(hinted).count == 3)
        session.requestHint()
        #expect(session.hintsRemaining == 0)
    }
}

// MARK: - The bus is one-way

@Suite @MainActor struct EventBusFairnessTests {
    /// Listeners (scene FX, music) react to what the bus says; nothing they
    /// can do feeds back into play. Posting arbitrary events, and running them
    /// through the scene state, must leave a session's score untouched.
    @Test func eventsNeverMoveTheScore() throws {
        let h = Harness()
        let board = Daily.freeBoard(mode: .chain, world: .ocean, seed: 7, dictionary: Fixtures.dictionary)
        let session = h.session(.chain, board: board, dictionary: Fixtures.dictionary)
        let word = try #require(board.chain?.allWords.min { ($0.count, $0) < ($1.count, $1) })
        session.submit(word)
        let before = (session.earnedPoints, session.streak, session.found)

        var fx = FXState(now: h.clock.now)
        let events: [WordEvent] = [
            .selectionChanged(length: 5), .wordFound(word: "zzz", points: 99, resonance: .rare),
            .wordRejected, .streakChanged(40), .puzzleComplete(score: 11_000),
        ]
        for event in events {
            h.bus.post(event)
            fx.handle(event, at: h.clock.now)
        }
        #expect(session.earnedPoints == before.0)
        #expect(session.streak == before.1)
        #expect(session.found == before.2)
        #expect(session.finalScore == nil)
        #expect(h.bus.posted?.seq == 1 + events.count, "bus numbers every post")
    }
}
