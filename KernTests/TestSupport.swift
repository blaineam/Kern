import Foundation
import KernCore
import Testing
@testable import Kern

/// A wall clock the test drives by hand — nothing here ever sleeps.
@MainActor
final class TestClock {
    var now: Date
    /// Noon local time, so adding or removing a few hours never crosses a day.
    init(_ start: Date = TestClock.noon(2027, 3, 10)) { now = start }
    func advance(_ seconds: TimeInterval) { now += seconds }
    func advanceDays(_ days: Int) {
        now = Calendar.current.date(byAdding: .day, value: days, to: now)!
    }

    static func noon(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
}

/// Records what the record book mirrors to Game Center.
@MainActor
final class RecordingMirror: ProgressMirror {
    private(set) var submissions: [(score: Int, leaderboard: String)] = []
    private(set) var reports: [String] = []

    func submit(score: Int, leaderboardID: String) async {
        submissions.append((score, leaderboardID))
    }

    func report(achievement id: String) {
        reports.append(id)
    }

    func submitted(to leaderboard: String) -> [Int] {
        submissions.filter { $0.leaderboard == leaderboard }.map(\.score)
    }

    func reportCount(_ achievement: GameCenterID.Achievement) -> Int {
        reports.filter { $0 == achievement.rawValue }.count
    }

    /// Progress hands leaderboard submits to an unstructured main-actor
    /// Task. Yielding lets every queued one run; no wall-clock waiting.
    func drain() async {
        for _ in 0..<50 { await Task.yield() }
    }
}

/// Throwaway defaults, so tests never read or write the player's real state.
final class ScratchDefaults {
    let suiteName = "kern.tests.\(UUID().uuidString)"
    let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: suiteName)! }

    deinit { defaults.removePersistentDomain(forName: suiteName) }
}

/// One fully isolated session environment: its own defaults, record book,
/// mirror, event bus and clock.
@MainActor
struct Harness {
    let scratch = ScratchDefaults()
    let mirror = RecordingMirror()
    let clock = TestClock()
    let bus = EventBus()
    let progress: Kern.Progress

    init() {
        let clock = self.clock
        progress = Kern.Progress(defaults: scratch.defaults, gameCenter: mirror, now: { clock.now })
    }

    var defaults: UserDefaults { scratch.defaults }

    func session(
        _ mode: GameMode, board: Daily.Board, dictionary: WordDictionary, isDaily: Bool = false
    ) -> GameSession {
        let clock = self.clock
        return GameSession(
            mode: mode, board: board, dictionary: dictionary, isDaily: isDaily, bus: bus,
            progress: progress, defaults: scratch.defaults, now: { clock.now })
    }

    func restore(_ mode: GameMode, board: Daily.Board, dictionary: WordDictionary) -> GameSession? {
        let clock = self.clock
        return GameSession.restoreDaily(
            mode: mode, board: board, dictionary: dictionary,
            progress: progress, defaults: scratch.defaults, now: { clock.now })
    }
}

/// The dictionary is ~immutable and costly to load; share one per process.
enum Fixtures {
    @MainActor static let dictionary: WordDictionary = try! WordDictionary()
}
