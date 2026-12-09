import Foundation
import KernCore

/// Where the relay lives. The same Worker serves the web guest page at `/kern/`.
enum FriendsConfig {
    static let defaultRelay = "https://tether-relay.wemiller.workers.dev"

    static var relayURL: URL {
        #if DEBUG
        // QA: point a debug build at a local relay (`wrangler dev --port 8799`).
        if let s = ScreenshotMode.value(for: "-KernRelayURL"), let url = URL(string: s) { return url }
        #endif
        if let s = Bundle.main.object(forInfoDictionaryKey: "KernTetherRelayURL") as? String,
           let url = URL(string: s) { return url }
        return URL(string: defaultRelay)!
    }

    /// The invite link a browser opens: Kern's own page, not the relay root.
    static func inviteURL(code: String, base: URL = relayURL) -> URL? {
        guard var c = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        c.path = "/kern/"
        c.queryItems = [URLQueryItem(name: "c", value: code)]
        return c.url
    }
}

/// Pure race rules, kept free of UI so they can be unit-tested.
enum RaceRules {
    /// Worlds a fresh race may draw: the ones whose palette carries no gold or yellow.
    static let freshWorlds: [WorldID] = WorldID.allCases.filter {
        ![.desert, .library, .park, .midnight, .easter, .summer].contains($0)
    }

    /// Everyone gets the same world, seed and mode. A "daily race" is the day's
    /// seed and world sent explicitly, so players in other time zones race the
    /// same board and no one needs the same calendar day.
    static func config(round: Int, mode: GameMode, daily: Bool, now: Date = .now,
                       calendar: Calendar = .current, randomSeed: UInt64 = .random(in: .min ... .max),
                       randomWorld: WorldID? = nil) -> RaceConfig {
        if daily {
            return RaceConfig(
                round: round, mode: mode.rawValue,
                world: WorldID.ofDay(now, calendar: calendar).rawValue,
                seed: String(DailySeed.seed(mode: mode, day: now, calendar: calendar)), daily: true)
        }
        let world = randomWorld ?? freshWorlds.randomElement()!
        return RaceConfig(round: round, mode: mode.rawValue, world: world.rawValue,
                          seed: String(randomSeed), daily: false)
    }

    /// A start message is only acted on when it names a real mode, world and u64 seed.
    static func validate(_ c: RaceConfig) -> (mode: GameMode, world: WorldID, seed: UInt64)? {
        guard let mode = GameMode(rawValue: c.mode), let world = WorldID(rawValue: c.world),
              let seed = UInt64(c.seed), c.round > 0 else { return nil }
        return (mode, world, seed)
    }

    /// Longest display name shown or sent; relay peers are untrusted.
    static let maxNameLength = 24

    /// Peer names come off the wire: strip control and bidi-override characters,
    /// trim, and cap the length so a hostile peer cannot spoof or flood the UI.
    static func cleanName(_ raw: String) -> String {
        let bad: Set<Unicode.Scalar> = ["\u{202A}", "\u{202B}", "\u{202C}", "\u{202D}", "\u{202E}",
                                        "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}",
                                        "\u{200E}", "\u{200F}"]
        let kept = String(String.UnicodeScalarView(raw.unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !bad.contains($0)
        }))
        return String(kept.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNameLength))
    }

    /// A peer's progress is only believed inside plausible bounds (a Chain run
    /// is far below these); anything else is clamped so it cannot skew the
    /// scoreboard sort or overflow arithmetic.
    static func clamp(_ p: RaceProgress) -> RaceProgress {
        RaceProgress(round: p.round, points: min(max(p.points, 0), 100_000),
                     words: min(max(p.words, 0), 10_000), done: p.done,
                     ms: min(max(p.ms, 0), 24 * 3_600 * 1_000))
    }

    /// Par-normalized score from the two integers peers exchange.
    static func score(_ p: RaceProgress, board: Daily.Board) -> Int {
        Scoring.score(earnedPoints: p.points, parPoints: board.parPoints,
                      parWords: board.parWords, elapsed: Double(p.ms) / 1000)
    }

    struct Row: Identifiable, Equatable {
        var id: Int
        var name: String
        var progress: RaceProgress
        var score: Int
        var isMe: Bool
        var rank: Int?
    }

    /// Finished players by score (ties: faster), then everyone still playing by points.
    static func standings(_ progress: [Int: RaceProgress], names: [Int: String], me: Int?,
                          board: Daily.Board) -> [Row] {
        var rows = progress.map { id, p in
            Row(id: id, name: names[id] ?? "?", progress: p, score: score(p, board: board),
                isMe: id == me, rank: nil)
        }
        rows.sort { a, b in
            if a.progress.done != b.progress.done { return a.progress.done }
            if a.progress.done {
                if a.score != b.score { return a.score > b.score }
                if a.progress.ms != b.progress.ms { return a.progress.ms < b.progress.ms }
            } else {
                if a.progress.points != b.progress.points { return a.progress.points > b.progress.points }
                if a.progress.ms != b.progress.ms { return a.progress.ms < b.progress.ms }
            }
            return a.id < b.id
        }
        var rank = 0
        for i in rows.indices where rows[i].progress.done { rank += 1; rows[i].rank = rank }
        return rows
    }
}
