import KernCore
import MillerKit
import Testing
@testable import Kern

@Suite @MainActor struct AppSmokeTests {
    @Test func everyWorldHasASpec() {
        for id in WorldID.allCases {
            #expect(WorldCatalog.world(for: id).id == id, "missing World spec for \(id.rawValue)")
        }
        #expect(WorldCatalog.all.count == WorldID.allCases.count)
    }

    @Test func screenshotModeReadsLaunchArgument() {
        // Not launched with the flag in a unit-test host.
        #expect(ScreenshotMode.scene == nil)
        #expect(!ScreenshotMode.isActive)
    }

    @Test func suiteAppIdentity() {
        #expect(SuiteApp.kern.name == "Kern")
        #expect(SuiteApp.kern.supportURL == nil, "paid game must not carry a funding link")
    }

    @Test func hintsPointAtRealTargetsAndRunOut() throws {
        let dictionary = try WordDictionary()
        let board = Daily.freeBoard(mode: .chain, world: .ocean, seed: 7, dictionary: dictionary)
        let session = GameSession(mode: .chain, board: board, dictionary: dictionary, isDaily: false)
        #expect(session.hintsRemaining == 3)
        for expected in [2, 1, 0] {
            session.requestHint()
            #expect(session.hintsRemaining == expected)
            guard case .chainPath(let path) = try #require(session.hint).target else {
                Issue.record("chain hint must carry the word's full path")
                return
            }
            #expect(path.count >= 2, "the path spells a whole word (qu counts double)")
            #expect(path.allSatisfy { (0..<16).contains($0) })
            #expect(Set(path).count == path.count, "no tile repeats within a word")
        }
        session.requestHint()
        #expect(session.hintsRemaining == 0, "hints must not go negative")
    }

    @Test func dailyProgressSurvivesRestore() throws {
        let dictionary = try WordDictionary()
        let board = Daily.board(mode: .chain, dictionary: dictionary)
        let chain = try #require(board.chain)
        let word = try #require(
            chain.allWords.sorted { ($0.count, $0) < ($1.count, $1) }.first)

        // Scratch defaults + record book: never write the simulator's real daily.
        let h = Harness()
        let session = GameSession(
            mode: .chain, board: board, dictionary: dictionary,
            progress: h.progress, defaults: h.defaults)
        #expect(session.submit(word) != .notAWord)
        session.requestHint()
        let earned = session.earnedPoints

        let restored = try #require(
            GameSession.restoreDaily(
                mode: .chain, board: board, dictionary: dictionary,
                progress: h.progress, defaults: h.defaults))
        #expect(restored.found.map(\.word) == [word])
        #expect(restored.earnedPoints == earned)
        #expect(restored.hintsRemaining == 2)
        #expect(restored.finalScore == nil)
    }

    @Test func freeBoardsRespectTheChosenWorld() throws {
        let dictionary = try WordDictionary()
        let board = Daily.freeBoard(mode: .search, world: .halloween, seed: 3, dictionary: dictionary)
        #expect(board.world == .halloween)
        #expect(board.search != nil)
        #expect(board.parPoints > 0)
    }
}
