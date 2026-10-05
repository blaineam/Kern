import Foundation
import KernCore
import Testing
@testable import Kern

/// The record book is local truth and Game Center only mirrors it, so these
/// pin both halves: what is stored, and exactly what is submitted/reported.
@Suite @MainActor struct ProgressTests {
    private func complete(
        _ h: Harness, _ mode: GameMode, score: Int, quality: Double = 1,
        elapsed: TimeInterval = 60, isDaily: Bool = true
    ) {
        h.progress.recordCompletion(
            mode: mode, world: .ocean, score: score, quality: quality,
            elapsed: elapsed, isDaily: isDaily)
    }

    private func completeAllDailies(_ h: Harness, scores: [Int] = [100, 200, 300]) {
        for (mode, score) in zip(GameMode.allCases, scores) { complete(h, mode, score: score) }
    }

    private func streak(_ h: Harness) -> Int { h.defaults.integer(forKey: "kern.streak.days") }

    // MARK: Daily scores

    @Test func firstDailyCompletionIsStoredAndSubmittedToItsModeBoard() async {
        let h = Harness()
        complete(h, .wheel, score: 812)
        await h.mirror.drain()

        #expect(h.progress.dailyScore(day: h.clock.now, mode: .wheel) == 812)
        #expect(h.progress.dailyScore(day: h.clock.now, mode: .chain) == nil)
        #expect(h.mirror.submitted(to: GameCenterID.daily(.wheel)) == [812])
        #expect(h.mirror.submitted(to: GameCenterID.daily(.chain)).isEmpty)
    }

    @Test func aSameDayReplayNeitherOverwritesNorResubmits() async {
        let h = Harness()
        complete(h, .search, score: 400)
        complete(h, .search, score: 999)
        await h.mirror.drain()

        #expect(h.progress.dailyScore(day: h.clock.now, mode: .search) == 400)
        #expect(h.mirror.submitted(to: GameCenterID.daily(.search)) == [400])
    }

    @Test func theNextDayIsAFreshDailySlot() async {
        let h = Harness()
        complete(h, .chain, score: 300)
        h.clock.advanceDays(1)
        complete(h, .chain, score: 500)
        await h.mirror.drain()

        #expect(h.progress.dailyScore(day: h.clock.now, mode: .chain) == 500)
        #expect(h.mirror.submitted(to: GameCenterID.daily(.chain)) == [300, 500])
    }

    @Test func freePlayNeverTouchesDailyBoardsOrStreak() async {
        let h = Harness()
        for mode in GameMode.allCases { complete(h, mode, score: 100, isDaily: false) }
        await h.mirror.drain()

        for mode in GameMode.allCases {
            #expect(h.progress.dailyScore(day: h.clock.now, mode: mode) == nil)
            #expect(h.mirror.submitted(to: GameCenterID.daily(mode)).isEmpty)
        }
        #expect(h.mirror.submitted(to: GameCenterID.dailyCombined).isEmpty)
        #expect(!h.progress.isUnlocked(.firstLigature))
        #expect(streak(h) == 0)
        // …but it still counts toward lifetime ems.
        #expect(h.progress.lifetimeEms == 300)
    }

    @Test func allThreeDailiesUnlockFirstLigatureAndSubmitTheCombinedSum() async {
        let h = Harness()
        complete(h, .wheel, score: 100)
        complete(h, .search, score: 200)
        #expect(!h.progress.isUnlocked(.firstLigature), "two of three is not a full day")
        complete(h, .chain, score: 300)
        await h.mirror.drain()

        #expect(h.progress.isUnlocked(.firstLigature))
        #expect(h.mirror.reportCount(.firstLigature) == 1)
        #expect(h.mirror.submitted(to: GameCenterID.dailyCombined) == [600])
        #expect(streak(h) == 1)
    }

    // MARK: Streak

    @Test func consecutiveDaysGrowTheStreakAndAGapResetsIt() {
        let h = Harness()
        completeAllDailies(h)
        #expect(streak(h) == 1)

        h.clock.advanceDays(1)
        completeAllDailies(h)
        #expect(streak(h) == 2)

        h.clock.advanceDays(1)
        completeAllDailies(h)
        #expect(streak(h) == 3)

        h.clock.advanceDays(2)   // skipped a day
        completeAllDailies(h)
        #expect(streak(h) == 1)
    }

    @Test func replayingAFinishedDayNeverDoubleCountsTheStreak() {
        let h = Harness()
        completeAllDailies(h)
        completeAllDailies(h)
        h.clock.advance(3_600)
        completeAllDailies(h)
        #expect(streak(h) == 1)
    }

    @Test func thirtyDayStreakUnlocksLeadingOnce() {
        let h = Harness()
        for day in 1...31 {
            completeAllDailies(h)
            #expect(h.progress.isUnlocked(.leading) == (day >= 30), "day \(day)")
            h.clock.advanceDays(1)
        }
        #expect(h.mirror.reportCount(.leading) == 1)
    }

    // MARK: Personal bests

    @Test func bestScoreOnlyEverRises() {
        let h = Harness()
        complete(h, .chain, score: 500, isDaily: false)
        complete(h, .chain, score: 300, isDaily: false)
        #expect(h.progress.bestScore(mode: .chain) == 500)
        complete(h, .chain, score: 700, isDaily: false)
        #expect(h.progress.bestScore(mode: .chain) == 700)
        #expect(h.progress.bestScore(mode: .wheel) == nil, "bests are per mode")
    }

    @Test func bestTimeCountsOnlyFasterFullSolves() {
        let h = Harness()
        complete(h, .search, score: 200, quality: 0.4, elapsed: 10, isDaily: false)
        #expect(h.progress.bestTime(mode: .search) == nil, "a quick cash-out is not a record")

        complete(h, .search, score: 900, quality: 1, elapsed: 120, isDaily: false)
        #expect(h.progress.bestTime(mode: .search) == 120)

        complete(h, .search, score: 900, quality: 1, elapsed: 150, isDaily: false)
        #expect(h.progress.bestTime(mode: .search) == 120, "slower solve must not replace it")

        complete(h, .search, score: 900, quality: 1, elapsed: 90, isDaily: false)
        #expect(h.progress.bestTime(mode: .search) == 90)
    }

    @Test func fullBleedNeedsAFullSolve() {
        let h = Harness()
        complete(h, .chain, score: 300, quality: 0.99, isDaily: false)
        #expect(!h.progress.isUnlocked(.fullBleed))
        complete(h, .chain, score: 300, quality: 1, isDaily: false)
        #expect(h.progress.isUnlocked(.fullBleed))
    }

    @Test func lifetimeEmsAccumulateAndSubmitTheRunningTotal() async {
        let h = Harness()
        complete(h, .chain, score: 250, isDaily: false)
        complete(h, .wheel, score: 750, isDaily: false)
        await h.mirror.drain()
        #expect(h.progress.lifetimeEms == 1_000)
        #expect(h.mirror.submitted(to: GameCenterID.alltimeEms) == [250, 1_000])
    }

    // MARK: Words and achievements

    @Test func kemingUnlocksOnAnRnWordAndReportsOnce() {
        let h = Harness()
        h.progress.recordWord("cat", tier: nil, world: .ocean)
        #expect(!h.progress.isUnlocked(.keming))
        h.progress.recordWord("turn", tier: nil, world: .ocean)
        h.progress.recordWord("barn", tier: nil, world: .ocean)
        #expect(h.progress.isUnlocked(.keming))
        #expect(h.mirror.reportCount(.keming) == 1, "unlocks must report exactly once")
        #expect(h.progress.lifetimeWords == 3)
    }

    @Test func emDashNeedsEightLetters() {
        let h = Harness()
        h.progress.recordWord("letters", tier: nil, world: .ocean)
        #expect(!h.progress.isUnlocked(.emDash))
        h.progress.recordWord("alphabet", tier: nil, world: .ocean)
        #expect(h.progress.isUnlocked(.emDash))
    }

    @Test func fontOfKnowledgeAtOneThousandWords() {
        let h = Harness()
        for _ in 0..<999 { h.progress.recordWord("cat", tier: nil, world: .ocean) }
        #expect(!h.progress.isUnlocked(.fontOfKnowledge))
        h.progress.recordWord("cat", tier: nil, world: .ocean)
        #expect(h.progress.isUnlocked(.fontOfKnowledge))
        #expect(h.progress.lifetimeWords == 1_000)
    }

    @Test func resonanceIsCountedPerWorldAndFiftyUnlocksThatWorldsAchievement() {
        let h = Harness()
        for _ in 0..<49 { h.progress.recordWord("tide", tier: .common, world: .ocean) }
        h.progress.recordWord("pine", tier: .rare, world: .forest)
        h.progress.recordWord("cat", tier: nil, world: .ocean)   // not resonant
        #expect(h.progress.resonanceCount(for: .ocean) == 49)
        #expect(h.progress.resonanceCount(for: .forest) == 1)
        #expect(!h.progress.isUnlocked(.deepCurrent))

        h.progress.recordWord("reef", tier: .rare, world: .ocean)
        #expect(h.progress.isUnlocked(.deepCurrent))
        #expect(!h.progress.isUnlocked(.oldGrowth))
        #expect(h.mirror.reportCount(.deepCurrent) == 1)
    }

    @Test func seasonalWorldsCountResonanceButHaveNoAchievement() {
        let h = Harness()
        for _ in 0..<60 { h.progress.recordWord("ghost", tier: .common, world: .halloween) }
        #expect(h.progress.resonanceCount(for: .halloween) == 60)
        let resonanceAchievements = Set(WorldID.allCases.compactMap(GameCenterID.resonanceAchievement(for:)))
        #expect(h.mirror.reports.allSatisfy { id in
            !resonanceAchievements.contains { $0.rawValue == id }
        })
    }

    @Test func dayKeyIsZeroPaddedLocalDate() {
        #expect(Progress.dayKey(TestClock.noon(2027, 3, 9)) == "2027-03-09")
        #expect(Progress.dayKey(TestClock.noon(2026, 12, 31)) == "2026-12-31")
    }
}
