import Foundation
import KernCore
import Testing
@testable import Kern

/// The cross-play contract: the wire format the web page speaks, the rules that
/// decide the shared puzzle, and the scoreboard math every client must agree on.
@MainActor
struct FriendsTests {
    private func decode(_ json: String) throws -> RaceMessage {
        try JSONDecoder().decode(RaceMessage.self, from: Data(json.utf8))
    }

    private func json(_ m: RaceMessage) throws -> [String: Any] {
        let data = try JSONEncoder().encode(m)
        return try JSONSerialization.jsonObject(with: data) as! [String: Any]
    }

    // MARK: Wire format (mirrors Tether/web/public/kern/net.js)

    @Test func decodesTheWebStartMessage() throws {
        let m = try decode(#"{"k":"kn-start","round":2,"mode":"chain","world":"ocean","seed":"18446744073709551615","daily":true}"#)
        #expect(m == .start(RaceConfig(round: 2, mode: "chain", world: "ocean",
                                       seed: "18446744073709551615", daily: true)))
    }

    @Test func decodesTheWebProgressMessage() throws {
        let m = try decode(#"{"k":"kn-prog","round":1,"pts":12,"n":5,"done":true,"ms":41230}"#)
        #expect(m == .progress(RaceProgress(round: 1, points: 12, words: 5, done: true, ms: 41230)))
    }

    @Test func encodesTheKeysTheWebPageReads() throws {
        let start = try json(.start(RaceConfig(round: 3, mode: "wheel", world: "forest", seed: "42", daily: false)))
        #expect(start["k"] as? String == "kn-start")
        #expect(start["seed"] as? String == "42")   // a string: u64 does not survive a JSON number
        #expect(start["daily"] as? Bool == false)
        let prog = try json(.progress(RaceProgress(round: 3, points: 7, words: 3, done: false, ms: 900)))
        #expect(prog["k"] as? String == "kn-prog")
        #expect(prog["pts"] as? Int == 7 && prog["n"] as? Int == 3 && prog["ms"] as? Int == 900)
        #expect(prog["done"] as? Bool == false)
    }

    @Test func otherGamesMessagesAreIgnoredNotFatal() throws {
        #expect(try decode(#"{"k":"tb-start","seed":"1"}"#) == .unknown("tb-start"))
    }

    // MARK: Rules

    @Test func dailyRaceSendsTheDaysSeedAndWorld() {
        let day = TestClock.noon(2026, 12, 2)
        for mode in GameMode.allCases {
            let c = RaceRules.config(round: 1, mode: mode, daily: true, now: day)
            #expect(c.daily)
            #expect(c.seed == String(DailySeed.seed(mode: mode, day: day)))
            #expect(c.world == WorldID.ofDay(day).rawValue)
        }
    }

    @Test func freshRaceUsesTheGivenSeedAndWorld() {
        let c = RaceRules.config(round: 4, mode: .search, daily: false, randomSeed: 99, randomWorld: .river)
        #expect(c == RaceConfig(round: 4, mode: "search", world: "river", seed: "99", daily: false))
    }

    @Test func freshRacesNeverDrawAGoldWorld() {
        #expect(!RaceRules.freshWorlds.isEmpty)
        for gold in [WorldID.desert, .library, .park, .midnight, .easter, .summer] {
            #expect(!RaceRules.freshWorlds.contains(gold))
        }
        for _ in 0..<50 {
            let c = RaceRules.config(round: 1, mode: .wheel, daily: false)
            #expect(RaceRules.freshWorlds.map(\.rawValue).contains(c.world))
        }
    }

    @Test func validateRejectsGarbage() {
        let ok = RaceConfig(round: 1, mode: "wheel", world: "ocean", seed: "5", daily: false)
        #expect(RaceRules.validate(ok) != nil)
        var bad = ok; bad.mode = "nope"; #expect(RaceRules.validate(bad) == nil)
        bad = ok; bad.world = "mars"; #expect(RaceRules.validate(bad) == nil)
        bad = ok; bad.seed = "-1"; #expect(RaceRules.validate(bad) == nil)
        bad = ok; bad.seed = "1e9"; #expect(RaceRules.validate(bad) == nil)
        bad = ok; bad.round = 0; #expect(RaceRules.validate(bad) == nil)
    }

    /// A daily race is just the free board for the day's world and seed, which is
    /// what lets the wire carry (world, seed) instead of a calendar day.
    @Test func dailyBoardEqualsFreeBoardForItsSeedAndWorld() throws {
        let dictionary = try WordDictionary()
        let day = TestClock.noon(2026, 12, 2)
        for mode in GameMode.allCases {
            let daily = Daily.board(mode: mode, day: day, dictionary: dictionary)
            let free = Daily.freeBoard(mode: mode, world: WorldID.ofDay(day),
                                       seed: DailySeed.seed(mode: mode, day: day), dictionary: dictionary)
            #expect(daily.world == free.world)
            #expect(daily.parPoints == free.parPoints && daily.parWords == free.parWords)
            #expect(daily.wheel?.placements.map(\.word) == free.wheel?.placements.map(\.word))
            #expect(daily.search?.placements.map(\.word) == free.search?.placements.map(\.word))
            #expect(daily.chain?.allWords == free.chain?.allWords)
        }
    }

    // MARK: Scoreboard

    @Test func scoreUsesTheSharedFormulaFromWholeMilliseconds() throws {
        let dictionary = try WordDictionary()
        let board = Daily.freeBoard(mode: .chain, world: .ocean, seed: 7, dictionary: dictionary)
        let p = RaceProgress(round: 1, points: board.parPoints, words: 10, done: true, ms: 61_500)
        #expect(RaceRules.score(p, board: board)
                == Scoring.score(earnedPoints: board.parPoints, parPoints: board.parPoints,
                                 parWords: board.parWords, elapsed: 61.5))
        // Par and instant is a perfect 11,000; nothing earned is 0.
        let instant = RaceProgress(round: 1, points: board.parPoints, words: 1, done: true, ms: 0)
        #expect(RaceRules.score(instant, board: board) == 11_000)
        #expect(RaceRules.score(RaceProgress(round: 1, points: 0, words: 0, done: true, ms: 0), board: board) == 0)
    }

    @Test func standingsRankFinishersByScoreThenTheRestByPoints() throws {
        let dictionary = try WordDictionary()
        let board = Daily.freeBoard(mode: .search, world: .forest, seed: 11, dictionary: dictionary)
        let par = board.parPoints
        let progress: [Int: RaceProgress] = [
            0: RaceProgress(round: 1, points: par, words: 8, done: true, ms: 90_000),
            1: RaceProgress(round: 1, points: par, words: 8, done: true, ms: 30_000),   // same quality, faster
            2: RaceProgress(round: 1, points: par / 2, words: 3, done: false, ms: 5_000),
            3: RaceProgress(round: 1, points: par / 4, words: 1, done: false, ms: 2_000),
        ]
        let rows = RaceRules.standings(progress, names: [0: "A", 1: "B", 2: "C", 3: "D"], me: 2, board: board)
        #expect(rows.map(\.id) == [1, 0, 2, 3])
        #expect(rows.map(\.rank) == [1, 2, nil, nil])
        #expect(rows[0].score > rows[1].score)
        #expect(rows[2].isMe)
    }

    @Test func inviteLinkPointsAtKernsOwnPage() {
        let url = FriendsConfig.inviteURL(code: "ABCD", base: URL(string: "https://tether-relay.wemiller.workers.dev")!)
        #expect(url?.absoluteString == "https://tether-relay.wemiller.workers.dev/kern/?c=ABCD")
    }

    // MARK: Untrusted peer input

    @Test func peerNamesAreCappedAndStrippedOfControlAndBidiCharacters() {
        let hostile = "\u{202E}Eve\u{0007}" + String(repeating: "x", count: 200)
        let clean = RaceRules.cleanName(hostile)
        #expect(clean.count <= RaceRules.maxNameLength)
        #expect(!clean.unicodeScalars.contains("\u{202E}"))
        #expect(!clean.unicodeScalars.contains("\u{0007}"))
        #expect(RaceRules.cleanName("  Ann  ") == "Ann")
    }

    @Test func peerProgressIsClampedToPlausibleBounds() {
        let wild = RaceProgress(round: 1, points: Int.max, words: -5, done: true, ms: Int.min)
        let c = RaceRules.clamp(wild)
        #expect(c.points == 100_000)
        #expect(c.words == 0)
        #expect(c.ms == 0)
    }

    @Test func invisibleOrZalgoNamesAreNeutralised() {
        // Only zero-width and bidi characters: nothing visible, so it falls back.
        let ghost = "\u{200B}\u{2060}\u{FEFF}\u{202E}\u{2066}"
        #expect(RaceRules.cleanName(ghost).isEmpty)
        #expect(!RaceRules.displayName(ghost).isEmpty)
        // A line separator cannot break the roster row; combining marks are capped.
        #expect(!RaceRules.cleanName("A\u{2028}B").unicodeScalars.contains("\u{2028}"))
        let zalgo = "e" + String(repeating: "\u{0301}", count: 50)
        #expect(RaceRules.cleanName(zalgo).unicodeScalars.count <= 3)
        // A family emoji keeps its joiners.
        #expect(RaceRules.cleanName("\u{1F468}\u{200D}\u{1F469}") == "\u{1F468}\u{200D}\u{1F469}")
    }

    @Test func absurdRoundNumbersAreRejected() {
        // `round + 1` on Int.max would trap when a guest later becomes host.
        let cfg = RaceConfig(round: Int.max, mode: "wheel", world: "ocean", seed: "1", daily: false)
        #expect(RaceRules.validate(cfg) == nil)
        var ok = cfg; ok.round = RaceRules.maxRound
        #expect(RaceRules.validate(ok) != nil)
        ok.round = RaceRules.maxRound + 1
        #expect(RaceRules.validate(ok) == nil)
    }
}
