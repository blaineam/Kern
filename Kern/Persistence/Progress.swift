import Foundation
import KernCore

/// Local truth for all progress — scores, streaks, lifetime counts,
/// achievement state. Game Center mirrors this; declining GC costs only
/// online standings. Keys are namespaced `kern.*` in standard defaults.
/// Where the record book mirrors to. Game Center in production; a recording
/// fake in tests, so what gets submitted and reported is assertable.
@MainActor
protocol ProgressMirror: AnyObject {
    func submit(score: Int, leaderboardID: String) async
    func report(achievement id: String)
}

extension GameCenterService: ProgressMirror {}

@MainActor
final class Progress {
    static let shared = Progress()

    private let defaults: UserDefaults
    private let gameCenter: any ProgressMirror
    /// Wall-clock reader for day keys and streaks. Production reads `Date.now`;
    /// tests inject a clock so "yesterday" is something they can drive.
    private let now: @MainActor () -> Date

    init(
        defaults: UserDefaults = .standard,
        gameCenter: any ProgressMirror = GameCenterService.shared,
        now: @escaping @MainActor () -> Date = { .now }
    ) {
        self.defaults = defaults
        self.gameCenter = gameCenter
        self.now = now
    }

    private enum Key {
        static let lifetimeWords = "kern.lifetime.words"
        static let lifetimeEms = "kern.lifetime.ems"
        static let dailyPrefix = "kern.daily."          // + yyyy-MM-dd.mode → score
        static let streak = "kern.streak.days"
        static let streakLastDay = "kern.streak.lastDay"
        static let resonancePrefix = "kern.resonance."  // + world → count
        static let achievedPrefix = "kern.achieved."    // + achievement raw → bool
        static let bestScorePrefix = "kern.best.score." // + mode → Int
        static let bestTimePrefix = "kern.best.time."   // + mode → seconds
    }

    // MARK: - Words

    var lifetimeWords: Int { defaults.integer(forKey: Key.lifetimeWords) }
    var lifetimeEms: Int { defaults.integer(forKey: Key.lifetimeEms) }

    func resonanceCount(for world: WorldID) -> Int {
        defaults.integer(forKey: Key.resonancePrefix + world.rawValue)
    }

    func recordWord(_ word: String, tier: Resonance.Tier?, world: WorldID) {
        defaults.set(lifetimeWords + 1, forKey: Key.lifetimeWords)
        if word.contains("rn") { unlock(.keming) }
        if word.count >= 8 { unlock(.emDash) }
        if lifetimeWords >= 1000 { unlock(.fontOfKnowledge) }
        if tier != nil {
            let count = resonanceCount(for: world) + 1
            defaults.set(count, forKey: Key.resonancePrefix + world.rawValue)
            if count >= 50, let achievement = GameCenterID.resonanceAchievement(for: world) {
                unlock(achievement)
            }
        }
    }

    // MARK: - Completions

    func dailyScore(day: Date = .now, mode: GameMode) -> Int? {
        let key = Key.dailyPrefix + Self.dayKey(day) + "." + mode.rawValue
        return defaults.object(forKey: key) as? Int
    }

    /// Personal bests across daily AND endless — one pool per mode.
    func bestScore(mode: GameMode) -> Int? {
        defaults.object(forKey: Key.bestScorePrefix + mode.rawValue) as? Int
    }

    func bestTime(mode: GameMode) -> TimeInterval? {
        defaults.object(forKey: Key.bestTimePrefix + mode.rawValue) as? TimeInterval
    }

    func recordCompletion(
        mode: GameMode, world: WorldID, score: Int, quality: Double,
        elapsed: TimeInterval, isDaily: Bool
    ) {
        defaults.set(lifetimeEms + score, forKey: Key.lifetimeEms)
        submit(score: lifetimeEms, to: GameCenterID.alltimeEms)
        if quality >= 1 { unlock(.fullBleed) }

        if score > (bestScore(mode: mode) ?? Int.min) {
            defaults.set(score, forKey: Key.bestScorePrefix + mode.rawValue)
        }
        // Best time means the fastest FULL solve — an early cash-out at 40%
        // of par finishing quickly is not a record.
        if quality >= 1, elapsed < (bestTime(mode: mode) ?? .infinity) {
            defaults.set(elapsed, forKey: Key.bestTimePrefix + mode.rawValue)
        }

        guard isDaily else { return }
        let today = now()
        let day = Self.dayKey(today)
        let key = Key.dailyPrefix + day + "." + mode.rawValue
        // First completion of the day scores; replays never resubmit.
        guard defaults.object(forKey: key) == nil else { return }
        defaults.set(score, forKey: key)
        submit(score: score, to: GameCenterID.daily(mode))

        let todays = GameMode.allCases.compactMap { dailyScore(day: today, mode: $0) }
        if todays.count == GameMode.allCases.count {
            unlock(.firstLigature)
            submit(score: todays.reduce(0, +), to: GameCenterID.dailyCombined)
            advanceStreak(day: day, today: today)
        }
    }

    private func advanceStreak(day: String, today: Date) {
        let last = defaults.string(forKey: Key.streakLastDay)
        guard last != day else { return }
        let yesterday = Self.dayKey(Calendar.current.date(byAdding: .day, value: -1, to: today)!)
        let streak = (last == yesterday) ? defaults.integer(forKey: Key.streak) + 1 : 1
        defaults.set(streak, forKey: Key.streak)
        defaults.set(day, forKey: Key.streakLastDay)
        if streak >= 30 { unlock(.leading) }
    }

    // MARK: - Achievements

    func isUnlocked(_ achievement: GameCenterID.Achievement) -> Bool {
        defaults.bool(forKey: Key.achievedPrefix + achievement.rawValue)
    }

    private func unlock(_ achievement: GameCenterID.Achievement) {
        let key = Key.achievedPrefix + achievement.rawValue
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        gameCenter.report(achievement: achievement.rawValue)
    }

    private func submit(score: Int, to leaderboardID: String) {
        Task { await gameCenter.submit(score: score, leaderboardID: leaderboardID) }
    }

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
