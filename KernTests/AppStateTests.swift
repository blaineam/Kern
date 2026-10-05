import Foundation
import KernCore
import Testing
@testable import Kern

@Suite @MainActor struct RecentWordsTests {
    @Test func remembersTheLastFourBoardsPerMode() {
        let recent = RecentWords()
        for i in 1...5 { recent.remember(["w\(i)", "shared"], for: .wheel) }
        #expect(recent.words(for: .wheel) == ["w2", "w3", "w4", "w5", "shared"],
                "the oldest board must fall out after \(RecentWords.depth)")
        #expect(recent.words(for: .search).isEmpty, "modes are independent")
        recent.remember(["s1"], for: .search)
        #expect(recent.words(for: .search) == ["s1"])
        #expect(!recent.words(for: .wheel).contains("s1"))
    }
}

@Suite @MainActor struct SessionStoreTests {
    @Test func keepsSessionsByRouteUntilDropped() throws {
        let store = SessionStore()
        let h = Harness()
        let board = Daily.freeBoard(mode: .chain, world: .ocean, seed: 1, dictionary: Fixtures.dictionary)
        let a = h.session(.chain, board: board, dictionary: Fixtures.dictionary)
        let b = h.session(.chain, board: board, dictionary: Fixtures.dictionary)
        #expect(store.session(for: "free.chain") == nil)
        store.keep(a, for: "free.chain")
        store.keep(b, for: "daily.chain")
        #expect(store.session(for: "free.chain") === a)
        #expect(store.session(for: "daily.chain") === b)
        store.keep(b, for: "free.chain")
        #expect(store.session(for: "free.chain") === b, "keeping again replaces")
        store.drop("free.chain")
        #expect(store.session(for: "free.chain") == nil)
        #expect(store.session(for: "daily.chain") === b)
    }
}

@Suite @MainActor struct WorldShufflerTests {
    @Test func everyAvailableWorldVisitsBeforeAnyRepeatAndNeverTwiceInARow() {
        let pool = Set(WorldID.available(on: .now))
        let shuffler = WorldShuffler()
        var seen = [shuffler.current]
        for _ in 0..<(pool.count * 4 - 1) {
            shuffler.advance()
            seen.append(shuffler.current)
        }
        for bag in stride(from: 0, to: seen.count, by: pool.count) {
            let slice = seen[bag..<min(bag + pool.count, seen.count)]
            #expect(Set(slice) == pool, "bag \(bag / pool.count) skipped or repeated a world")
        }
        for (a, b) in zip(seen, seen.dropFirst()) {
            #expect(a != b, "same world twice in a row")
        }
        #expect(seen.allSatisfy(pool.contains), "an unavailable (out-of-season) world appeared")
    }
}

@Suite struct TutorialTests {
    @Test func showsOncePerModeUntilReset() {
        let scratch = ScratchDefaults()
        let d = scratch.defaults
        #expect(GameMode.allCases.allSatisfy { Tutorial.shouldShow($0, defaults: d) })
        Tutorial.markSeen(.chain, defaults: d)
        #expect(!Tutorial.shouldShow(.chain, defaults: d))
        #expect(Tutorial.shouldShow(.wheel, defaults: d), "seeing one mode's card hides only that one")
        for mode in GameMode.allCases { Tutorial.markSeen(mode, defaults: d) }
        Tutorial.reset(defaults: d)
        #expect(GameMode.allCases.allSatisfy { Tutorial.shouldShow($0, defaults: d) },
                "Settings → replay tutorial must bring every card back")
    }
}

@Suite struct ScreenshotModeTests {
    @Test func readsTheValueAfterAFlag() {
        let args = ["Kern", "-KernLaunchRoute", "wheel", "-KernWorld", "forest", "-KernDemoSolve", "4"]
        #expect(ScreenshotMode.value(for: "-KernLaunchRoute", in: args) == "wheel")
        #expect(ScreenshotMode.value(for: "-KernWorld", in: args).flatMap(WorldID.init(rawValue:)) == .forest)
        #expect(ScreenshotMode.value(for: "-KernDemoSolve", in: args).flatMap(Int.init) == 4)
        #expect(ScreenshotMode.value(for: "-KernDemoHint", in: args) == nil)
    }

    @Test func malformedArgumentsAreIgnoredNotCrashed() {
        #expect(ScreenshotMode.value(for: "-KernLaunchRoute", in: ["Kern", "-KernLaunchRoute"]) == nil,
                "a flag with no value must not read past the end")
        let args = ["Kern", "-KernWorld", "atlantis", "-KernDemoSolve", "lots"]
        #expect(ScreenshotMode.value(for: "-KernWorld", in: args).flatMap(WorldID.init(rawValue:)) == nil)
        #expect(ScreenshotMode.value(for: "-KernDemoSolve", in: args).flatMap(Int.init) == nil)
    }

    @Test func theTestHostIsNotACaptureRun() {
        #expect(!ScreenshotMode.isActive, "capture mode would suppress the record book")
        #expect(ScreenshotMode.worldOverride == nil)
        #expect(ScreenshotMode.demoSolveCount == nil)
        #expect(!ScreenshotMode.demoHint)
    }
}
