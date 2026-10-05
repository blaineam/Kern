import Foundation
import KernCore
import Testing
@testable import Kern

/// Dailies survive navigation and relaunch through a snapshot. Every test
/// here writes to throwaway defaults — never the simulator's real daily.
@Suite @MainActor struct SnapshotRestoreTests {
    private let dictionary = Fixtures.dictionary

    private func board(_ mode: GameMode, seed: UInt64 = 9) -> Daily.Board {
        Daily.freeBoard(mode: mode, world: .river, seed: seed, dictionary: dictionary)
    }

    @Test func wheelRestoresFilledSlotsBonusWordsAndHints() throws {
        let h = Harness()
        let board = board(.wheel)
        let wheel = try #require(board.wheel)
        let session = h.session(.wheel, board: board, dictionary: dictionary, isDaily: true)
        session.submit(wheel.placements[1].word)
        let bonus = wheel.bonusWords.subtracting(wheel.placements.map(\.word)).sorted().first
        if let bonus { session.submit(bonus) }
        session.requestHint()
        h.clock.advance(30)
        session.setAway(true)

        let restored = try #require(h.restore(.wheel, board: board, dictionary: dictionary))
        #expect(restored.found == session.found)
        #expect(restored.filledPlacements == [1])
        #expect(restored.earnedPoints == session.earnedPoints)
        #expect(restored.hintsRemaining == 2)
        #expect(restored.streak == session.streak)
        #expect(restored.elapsed == 30)
        if let bonus { #expect(restored.found.first { $0.word == bonus }?.isBonus == true) }
        // Silent rehydration: restoring must not count the words again.
        #expect(h.progress.lifetimeWords == session.found.count)
    }

    @Test func searchRestoresFoundWordsAndCanStillComplete() throws {
        let h = Harness()
        let board = board(.search)
        let search = try #require(board.search)
        let session = h.session(.search, board: board, dictionary: dictionary, isDaily: true)
        for p in search.placements.dropLast() { session.submit(p.word) }

        let restored = try #require(h.restore(.search, board: board, dictionary: dictionary))
        #expect(Set(restored.found.map(\.word)) == Set(search.placements.dropLast().map(\.word)))
        #expect(!restored.isComplete)
        restored.submit(search.placements.last!.word)
        #expect(restored.isComplete, "a restored board must still finish")
    }

    @Test func aFinishedDailyRestoresFrozen() throws {
        let h = Harness()
        let board = board(.chain)
        let session = h.session(.chain, board: board, dictionary: dictionary, isDaily: true)
        let word = try #require(board.chain?.allWords.min { ($0.count, $0) < ($1.count, $1) })
        h.clock.advance(12)
        session.submit(word)
        h.clock.advance(8)
        session.finish()
        let score = try #require(session.finalScore)

        h.clock.advance(5_000)
        let restored = try #require(h.restore(.chain, board: board, dictionary: dictionary))
        #expect(restored.finalScore == score)
        #expect(restored.isComplete)
        #expect(restored.elapsedAtFinish == 20)
        h.clock.advance(100)
        #expect(restored.elapsed == 20, "a finished daily's clock must stay frozen")
        #expect(restored.submit(word) == .notOnBoard)
    }

    @Test func yesterdaysSnapshotIsIgnored() throws {
        let h = Harness()
        let board = board(.chain)
        let session = h.session(.chain, board: board, dictionary: dictionary, isDaily: true)
        session.submit(try #require(board.chain?.allWords.first))
        h.clock.advanceDays(1)
        #expect(h.restore(.chain, board: board, dictionary: dictionary) == nil)
    }

    @Test func aSnapshotWhoseWordsLeftTheBoardIsDiscardedWhole() throws {
        let h = Harness()
        let old = board(.search, seed: 9)
        let session = h.session(.search, board: old, dictionary: dictionary, isDaily: true)
        session.submit(try #require(old.search?.placements.first?.word))

        // A generator change mid-day: same mode, a board without that word.
        let word = old.search!.placements[0].word
        let new = try #require((10_000..<10_050).lazy.map { self.board(.search, seed: $0) }.first {
            !$0.search!.placements.contains { $0.word == word }
        })
        #expect(h.restore(.search, board: new, dictionary: dictionary) == nil,
                "half-restoring a stale snapshot corrupts state")
        // The intact board still restores, so the nil above is the re-verification.
        #expect(h.restore(.search, board: old, dictionary: dictionary) != nil)
    }

    @Test func corruptSnapshotDataRestoresNothing() {
        let h = Harness()
        h.defaults.set(Data("not json".utf8), forKey: "kern.session.wheel")
        #expect(h.restore(.wheel, board: board(.wheel), dictionary: dictionary) == nil)
        h.defaults.set("a string", forKey: "kern.session.wheel")
        #expect(h.restore(.wheel, board: board(.wheel), dictionary: dictionary) == nil)
    }

    @Test func freePlayNeverWritesASnapshot() throws {
        let h = Harness()
        let board = board(.chain)
        let session = h.session(.chain, board: board, dictionary: dictionary, isDaily: false)
        session.submit(try #require(board.chain?.allWords.first))
        session.pause()
        session.finish()
        #expect(h.defaults.data(forKey: "kern.session.chain") == nil)
        #expect(h.restore(.chain, board: board, dictionary: dictionary) == nil)
    }

    @Test func modesKeepSeparateSnapshots() throws {
        let h = Harness()
        let chainBoard = board(.chain)
        let chain = h.session(.chain, board: chainBoard, dictionary: dictionary, isDaily: true)
        let chainWord = try #require(chainBoard.chain?.allWords.first)
        chain.submit(chainWord)
        #expect(h.defaults.data(forKey: "kern.session.chain") != nil)
        #expect(h.restore(.search, board: board(.search), dictionary: dictionary) == nil)

        // A second mode's daily must not overwrite the first's snapshot.
        let searchBoard = board(.search)
        let searchWord = try #require(searchBoard.search?.placements.first?.word)
        let search = h.session(.search, board: searchBoard, dictionary: dictionary, isDaily: true)
        search.submit(searchWord)
        let restoredChain = try #require(h.restore(.chain, board: chainBoard, dictionary: dictionary))
        let restoredSearch = try #require(h.restore(.search, board: searchBoard, dictionary: dictionary))
        #expect(restoredChain.found.map(\.word) == [chainWord])
        #expect(restoredSearch.found.map(\.word) == [searchWord])
    }
}
