import Foundation
import KernCore
import Testing
@testable import Kern

/// A clock the test drives by hand, so none of this has to sleep.
@MainActor
private final class FakeClock {
    var now: Date
    init(_ start: Date = Date(timeIntervalSince1970: 1_800_000_000)) { now = start }
    func advance(_ seconds: TimeInterval) { now += seconds }
}

/// Elapsed time is the speed half of every score, so the session's clock has
/// exactly one job: count play, and nothing else. These tests are the rules a
/// wall-clock `started` date broke — a phone call, a locked screen, a walk to
/// the menu and back all used to cost the player points.
@Suite @MainActor struct PauseTests {
    private func makeSession(
        mode: GameMode = .chain, seed: UInt64 = 11, clock: FakeClock, isDaily: Bool = false
    ) throws -> (GameSession, Daily.Board, WordDictionary) {
        let dictionary = try WordDictionary()
        let board = Daily.freeBoard(
            mode: mode, world: .ocean, seed: seed, dictionary: dictionary)
        let session = GameSession(
            mode: mode, board: board, dictionary: dictionary,
            isDaily: isDaily, now: { clock.now })
        return (session, board, dictionary)
    }

    @Test("the clock stops while the player is paused")
    func manualPauseStopsTheClock() throws {
        let clock = FakeClock()
        let (session, _, _) = try makeSession(clock: clock)

        clock.advance(20)
        #expect(session.elapsed == 20)

        session.pause()
        #expect(session.isPaused)
        clock.advance(600)
        #expect(session.elapsed == 20, "ten minutes paused cost the player time")

        session.resume()
        #expect(!session.isPaused)
        clock.advance(10)
        #expect(session.elapsed == 30)

        session.finish()
        #expect(session.elapsedAtFinish == 30)
    }

    @Test("losing focus stops the clock, and coming back starts it")
    func leavingTheAppStopsTheClock() throws {
        let clock = FakeClock()
        let (session, _, _) = try makeSession(clock: clock)

        clock.advance(15)
        session.setAway(true)          // scenePhase left .active
        clock.advance(3_600)           // an hour in another app
        session.setAway(false)         // and back
        clock.advance(15)

        #expect(!session.isPaused)
        #expect(session.elapsed == 30)
    }

    @Test("returning from the app switcher does not undo a deliberate pause")
    func manualPauseSurvivesAnAppSwitch() throws {
        let clock = FakeClock()
        let (session, _, _) = try makeSession(clock: clock)

        clock.advance(10)
        session.pause()
        session.setAway(true)
        clock.advance(300)
        session.setAway(false)

        #expect(session.isPaused, "the player still has to tap Resume")
        clock.advance(300)
        #expect(session.elapsed == 10)

        session.resume()
        clock.advance(5)
        #expect(session.elapsed == 15)
    }

    /// The fairness property, at the level a player experiences it: two runs
    /// that found the same words in the same playing seconds score the same,
    /// however much of one of them was spent paused.
    @Test("a run paused for an hour scores exactly what the same play time scores")
    func pausingCannotBuyAScore() throws {
        let dictionary = try WordDictionary()
        let board = Daily.freeBoard(
            mode: .chain, world: .ocean, seed: 21, dictionary: dictionary)
        let words = try #require(board.chain).allWords
            .sorted { ($0.count, $0) < ($1.count, $1) }
            .prefix(6)

        func run(pausing: Bool) -> Int? {
            let clock = FakeClock()
            let session = GameSession(
                mode: .chain, board: board, dictionary: dictionary,
                isDaily: false, now: { clock.now })
            for word in words {
                clock.advance(9)
                session.submit(word)
                if pausing {
                    // Think about it for a quarter of an hour, board hidden.
                    session.pause()
                    clock.advance(900)
                    session.resume()
                }
            }
            clock.advance(6)
            session.finish()
            return session.finalScore
        }

        let straight = run(pausing: false)
        #expect(straight != nil)
        #expect(run(pausing: true) == straight)
    }

    @Test("a finished puzzle's time never moves again")
    func finishFreezesTheClock() throws {
        let clock = FakeClock()
        let (session, _, _) = try makeSession(clock: clock)

        clock.advance(50)
        session.finish()
        let final = try #require(session.finalScore)

        // The completion card is still up while the app goes inactive and back.
        session.setAway(true)
        clock.advance(4_000)
        session.setAway(false)
        clock.advance(4_000)

        #expect(!session.isPaused, "a solved board is not a paused one")
        #expect(session.elapsed == 50)
        #expect(session.elapsedAtFinish == 50)
        session.finish()
        #expect(session.finalScore == final)
    }

    /// The same hole across a relaunch: a snapshot used to store wall time and
    /// restore by back-dating a start date, so the hours an app spent closed
    /// were charged to the player as soon as the numbers were re-read.
    @Test("a restored daily picks up its banked play time, not the wall clock")
    func snapshotCarriesPlayTimeOnly() throws {
        let clock = FakeClock()
        let dictionary = try WordDictionary()
        let board = Daily.board(mode: .search, dictionary: dictionary)
        let word = try #require(board.search?.placements.first?.word)
        let scratch = ScratchDefaults()
        let progress = Kern.Progress(defaults: scratch.defaults, gameCenter: RecordingMirror())

        let session = GameSession(
            mode: .search, board: board, dictionary: dictionary,
            isDaily: true, progress: progress, defaults: scratch.defaults, now: { clock.now })
        clock.advance(40)
        session.submit(word)
        session.setAway(true)          // backgrounded, and the snapshot banks 40s
        clock.advance(3_600)           // an hour with the app closed

        // Hoisted out of `#require`: the macro wraps its argument in a
        // `@Sendable` closure, which the clock injection can't cross.
        let rehydrated = GameSession.restoreDaily(
            mode: .search, board: board, dictionary: dictionary,
            progress: progress, defaults: scratch.defaults, now: { clock.now })
        let restored = try #require(rehydrated)
        #expect(restored.found.map(\.word) == [word])
        #expect(restored.elapsed == 40, "the hour away was charged to the player")
        clock.advance(25)
        #expect(restored.elapsed == 65, "a restored board's clock must run again")
    }

    @Test("pausing changes nothing about the board")
    func pausingLeavesTheBoardAlone() throws {
        let clock = FakeClock()
        let (session, board, _) = try makeSession(clock: clock)
        let letters = try #require(board.chain).letters

        session.pause()
        session.setAway(true)
        session.setAway(false)
        session.resume()

        #expect(session.board.chain?.letters == letters)
        #expect(session.board.parPoints == board.parPoints)
        #expect(session.board.parWords == board.parWords)
    }
}
