import Foundation
import Testing
@testable import KernCore

private let dict = try! WordDictionary()

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
}

// MARK: Chain paths

@Suite struct ChainPathTests {
    private func neighbours(_ a: Int, _ b: Int, size: Int) -> Bool {
        a != b && abs(a / size - b / size) <= 1 && abs(a % size - b % size) <= 1
    }

    /// Every simple path through the board that spells `word`, found the
    /// slow obvious way, so the engine's DFS has something independent to
    /// answer to.
    private func allPaths(_ word: String, in puzzle: ChainPuzzle) -> [[Int]] {
        let target = Array(word)
        var found: [[Int]] = []
        func extend(_ trail: [Int]) {
            if trail.count == target.count { found.append(trail); return }
            for next in 0..<(puzzle.size * puzzle.size)
            where !trail.contains(next)
                && neighbours(trail.last!, next, size: puzzle.size)
                && puzzle.letters[next] == target[trail.count] {
                extend(trail + [next])
            }
        }
        for start in 0..<(puzzle.size * puzzle.size) where puzzle.letters[start] == target[0] {
            extend([start])
        }
        return found
    }

    @Test func aTinyBoardGivesTheFirstPathFromTheLowestStart() {
        // c a / t s : every tile touches every other.
        let puzzle = ChainPuzzle(size: 2, letters: Array("cats"), dictionary: dict)
        #expect(puzzle.isFindable("cat"))
        #expect(puzzle.path(for: "cat") == [0, 1, 2])
        #expect(puzzle.path(for: "cats") == [0, 1, 2, 3])
        #expect(puzzle.startTile(for: "cat") == 0)
        #expect(puzzle.startTile(for: "sat") == 3)
        #expect(puzzle.path(for: "sat") == [3, 1, 2])
    }

    @Test func wordsOffTheBoardHaveNoPath() {
        let puzzle = ChainPuzzle(size: 2, letters: Array("cats"), dictionary: dict)
        #expect(puzzle.path(for: "dog") == nil)
        #expect(puzzle.path(for: "") == nil)
        #expect(puzzle.path(for: "catss") == nil, "no tile is used twice")
        #expect(puzzle.startTile(for: "dog") == nil)
        // A real word whose letters are all present but not walkable.
        let apart = ChainPuzzle(size: 4, letters: Array("qitsarnolimpduge"), dictionary: dict)
        #expect(apart.path(for: "quit") == nil)
        #expect(apart.startTile(for: "quit") == nil)
    }

    @Test func aDictionaryWordThatIsNotOnTheBoardIsNotFindable() throws {
        let puzzle = ChainPuzzle.generate(seed: 11, dictionary: dict)
        let candidates = ["zebra", "jumbo", "quartz", "fjord", "sphinx"]
        let word = try #require(candidates.first { dict.contains($0) && !puzzle.allWords.contains($0) })
        #expect(!puzzle.isFindable(word))
        #expect(puzzle.path(for: word) == nil)
    }

    @Test func everyFindableWordHasAGenuineLowestStartTrail() {
        for seed: UInt64 in [3, 11, 2_027] {
            let puzzle = ChainPuzzle.generate(seed: seed, dictionary: dict)
            #expect(!puzzle.allWords.isEmpty)
            for word in puzzle.allWords.sorted().prefix(120) {
                guard let trail = puzzle.path(for: word) else {
                    Issue.record("seed \(seed): findable word \(word) has no path")
                    continue
                }
                #expect(trail.count == word.count)
                #expect(String(trail.map { puzzle.letters[$0] }) == word, "the trail spells the word")
                #expect(Set(trail).count == trail.count, "no tile repeats")
                #expect(zip(trail, trail.dropFirst()).allSatisfy { neighbours($0, $1, size: puzzle.size) },
                        "each step is to an adjacent tile")
                let paths = allPaths(word, in: puzzle)
                #expect(paths.contains(trail))
                #expect(trail.first == paths.map { $0[0] }.min(), "deterministic: the lowest start wins")
                #expect(puzzle.startTile(for: word) == trail.first)
            }
        }
    }

    @Test func parIsUnreachableOnlyWhenTheBoardRunsOutOfWords() {
        let words: Set<String> = ["cat", "cats", "act"]
        #expect(ChainPuzzle.findsToReach(1, in: words, dictionary: dict) == 1)
        #expect(ChainPuzzle.findsToReach(1_000_000, in: words, dictionary: dict) == words.count,
                "an unreachable par asks for everything on the board")
        #expect(ChainPuzzle.findsToReach(5, in: [], dictionary: dict) == 0)
    }

    @Test func aBoardWithNoWordsHasNoPar() {
        let puzzle = ChainPuzzle(size: 2, letters: Array("zzzz"), dictionary: dict)
        #expect(puzzle.allWords.isEmpty)
        #expect(puzzle.parPoints == 0 && puzzle.parWords == 0)
    }
}

// MARK: Daily

@Suite struct DailyBoundaryTests {
    @Test func seedsChangeAcrossYearMonthAndLeapDayBoundaries() {
        let pairs: [(Date, Date)] = [
            (day(2026, 12, 31), day(2027, 1, 1)),
            (day(2026, 1, 31), day(2026, 2, 1)),
            (day(2028, 2, 28), day(2028, 2, 29)),
            (day(2028, 2, 29), day(2028, 3, 1)),
            (day(2026, 2, 28), day(2026, 3, 1)),
        ]
        for mode in GameMode.allCases {
            for (a, b) in pairs {
                #expect(DailySeed.seed(mode: mode, day: a, calendar: utc)
                    != DailySeed.seed(mode: mode, day: b, calendar: utc))
            }
        }
    }

    @Test func theDayIsThePlayersCalendarDayNotTheInstant() {
        // 23:30 UTC on Jan 1 is already Jan 2 in Auckland and still Jan 1 in UTC.
        var auckland = Calendar(identifier: .gregorian)
        auckland.timeZone = TimeZone(identifier: "Pacific/Auckland")!
        let instant = utc.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 23, minute: 30))!
        let sameLocalNoon = auckland.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 12))!
        #expect(DailySeed.seed(mode: .chain, day: instant, calendar: auckland)
            == DailySeed.seed(mode: .chain, day: sameLocalNoon, calendar: auckland))
        #expect(DailySeed.seed(mode: .chain, day: instant, calendar: auckland)
            != DailySeed.seed(mode: .chain, day: instant, calendar: utc))
    }

    @Test func aBoardCarriesItsModesParAndWorld() {
        let d = day(2027, 3, 10)
        for mode in GameMode.allCases {
            let board = Daily.board(mode: mode, day: d, dictionary: dict, calendar: utc)
            #expect(board.world == WorldID.ofDay(d, calendar: utc))
            let (chain, wheel, search) = (board.chain, board.wheel, board.search)
            switch mode {
            case .chain:
                #expect(chain != nil && wheel == nil && search == nil)
                #expect(board.parPoints == chain?.parPoints && board.parWords == chain?.parWords)
            case .wheel:
                #expect(wheel != nil && chain == nil && search == nil)
                #expect(board.parPoints == wheel?.parPoints && board.parWords == wheel?.parWords)
            case .search:
                #expect(search != nil && chain == nil && wheel == nil)
                #expect(board.parPoints == search?.parPoints && board.parWords == search?.parWords)
            }
            #expect(board.parWords > 0)
        }
    }

    @Test func dailiesAreIdenticalForTheSameDayAndDifferAcrossAYearBoundary() {
        let a = Daily.board(mode: .wheel, day: day(2026, 12, 31), dictionary: dict, calendar: utc)
        let again = Daily.board(mode: .wheel, day: day(2026, 12, 31), dictionary: dict, calendar: utc)
        let next = Daily.board(mode: .wheel, day: day(2027, 1, 1), dictionary: dict, calendar: utc)
        #expect(a.wheel?.placements == again.wheel?.placements)
        #expect(a.wheel?.placements != next.wheel?.placements)
    }

    @Test func shownWordsNameWhatTheBoardDisplayed() {
        let wheel = Daily.freeBoard(mode: .wheel, world: .ocean, seed: 9, dictionary: dict)
        let search = Daily.freeBoard(mode: .search, world: .forest, seed: 9, dictionary: dict)
        let chain = Daily.freeBoard(mode: .chain, world: .ocean, seed: 9, dictionary: dict)
        #expect(Daily.shownWords(wheel) == Set(wheel.wheel!.placements.map(\.word)))
        #expect(Daily.shownWords(search) == Set(search.search!.placements.map(\.word)))
        #expect(!Daily.shownWords(wheel).isEmpty && !Daily.shownWords(search).isEmpty)
        #expect(Daily.shownWords(chain).isEmpty, "chain has no placed words to steer away from")
    }

    @Test func freeBoardsHonourTheWorldAndSteerAwayFromRecentWords() {
        for mode in GameMode.allCases {
            let board = Daily.freeBoard(mode: mode, world: .winter, seed: 77, dictionary: dict)
            #expect(board.world == .winter && board.mode == mode)
        }
        let first = Daily.freeBoard(mode: .search, world: .ocean, seed: 5, dictionary: dict)
        let recent = Daily.shownWords(first)
        let steered = Daily.freeBoard(
            mode: .search, world: .ocean, seed: 5, dictionary: dict, avoiding: recent)
        #expect(steered.search?.placements != first.search?.placements,
                "a repeat seed shows a different sitting once its words are spent")
        let again = Daily.freeBoard(
            mode: .search, world: .ocean, seed: 5, dictionary: dict, avoiding: recent)
        #expect(again.search?.placements == steered.search?.placements, "steering is deterministic")
    }
}

// MARK: Worlds

@Suite struct WorldCalendarTests {
    @Test func everyWindowIsInclusiveAtBothEnds() {
        let edges: [(WorldID, (Int, Int), (Int, Int))] = [
            (.winter, (1, 8), (3, 19)), (.spring, (3, 20), (6, 20)), (.summer, (6, 21), (9, 21)),
            (.fourthofjuly, (6, 28), (7, 5)), (.autumn, (9, 22), (11, 30)),
            (.halloween, (10, 15), (11, 1)), (.harvest, (11, 15), (11, 30)),
            (.snowfall, (12, 1), (12, 26)), (.midnight, (12, 27), (1, 7)),
        ]
        func d(_ md: (Int, Int)) -> Date { day(2026, md.0, md.1) }
        func before(_ md: (Int, Int)) -> Date { utc.date(byAdding: .day, value: -1, to: d(md))! }
        func after(_ md: (Int, Int)) -> Date { utc.date(byAdding: .day, value: 1, to: d(md))! }
        for (world, from, through) in edges {
            #expect(world.isAvailable(on: d(from), calendar: utc), "\(world) opens on its first day")
            #expect(world.isAvailable(on: d(through), calendar: utc), "\(world) holds through its last day")
            #expect(!world.isAvailable(on: before(from), calendar: utc), "\(world) is closed the day before")
            #expect(!world.isAvailable(on: after(through), calendar: utc), "\(world) is closed the day after")
        }
    }

    @Test func midnightWrapsTheYearEndWithoutLeakingIntoTheMiddleOfTheYear() {
        for (m, dd, open) in [(12, 26, false), (12, 27, true), (12, 31, true), (1, 1, true),
                              (1, 7, true), (1, 8, false), (2, 14, false), (7, 4, false), (11, 30, false)] {
            #expect(WorldID.midnight.isAvailable(on: day(2027, m, dd), calendar: utc) == open, "\(m)/\(dd)")
        }
    }

    @Test func seasonalFlagMatchesTheTable() {
        for world in WorldID.allCases {
            let evergreen: Set<WorldID> = [.ocean, .sunset, .forest, .desert, .library, .park, .river, .printshop]
            #expect(world.isSeasonal == !evergreen.contains(world), "\(world)")
        }
    }

    @Test func easterIsASundayInItsLegalRangeForTwoCenturies() {
        for year in 1900...2100 {
            let (month, dayOfMonth) = WorldID.easterSunday(year: year)
            let date = day(year, month, dayOfMonth)
            #expect(utc.component(.weekday, from: date) == 1, "Easter \(year) must be a Sunday")
            let ordinal = month * 100 + dayOfMonth
            #expect(ordinal >= 322 && ordinal <= 425, "Easter \(year) falls between Mar 22 and Apr 25")
        }
    }

    @Test func easterEdgeYearsMatchTheAlmanac() {
        #expect(WorldID.easterSunday(year: 1818) == (3, 22), "earliest possible")
        #expect(WorldID.easterSunday(year: 2285) == (3, 22))
        #expect(WorldID.easterSunday(year: 1943) == (4, 25), "latest possible")
        #expect(WorldID.easterSunday(year: 2038) == (4, 25))
        #expect(WorldID.easterSunday(year: 2024) == (3, 31), "a leap year")
        #expect(WorldID.easterSunday(year: 2000) == (4, 23))
        #expect(WorldID.easterSunday(year: 2100) == (3, 28), "2100 is not a leap year, the century rule bites")
    }

    @Test func theEasterWindowRunsFourteenDaysBeforeToSevenAfter() {
        // Latest Easter: window Apr 11 ... May 2, spanning a month end.
        let easter2038 = WorldID.easter
        #expect(!easter2038.isAvailable(on: day(2038, 4, 10), calendar: utc))
        #expect(easter2038.isAvailable(on: day(2038, 4, 11), calendar: utc))
        #expect(easter2038.isAvailable(on: day(2038, 4, 30), calendar: utc))
        #expect(easter2038.isAvailable(on: day(2038, 5, 2), calendar: utc))
        #expect(!easter2038.isAvailable(on: day(2038, 5, 3), calendar: utc))
        // Earliest Easter: window Mar 8 ... Mar 29 in 2285.
        #expect(!easter2038.isAvailable(on: day(2285, 3, 7), calendar: utc))
        #expect(easter2038.isAvailable(on: day(2285, 3, 8), calendar: utc))
        #expect(easter2038.isAvailable(on: day(2285, 3, 29), calendar: utc))
        #expect(!easter2038.isAvailable(on: day(2285, 3, 30), calendar: utc))
        // Leap-year February never opens it (Easter 2024 is Mar 31).
        #expect(!easter2038.isAvailable(on: day(2024, 2, 29), calendar: utc))
        #expect(easter2038.isAvailable(on: day(2024, 3, 17), calendar: utc))
        #expect(!easter2038.isAvailable(on: day(2024, 3, 16), calendar: utc))
    }

    @Test func noDayOfFiveYearsIsWithoutAWorldAndTheDailyPickIsStable() {
        var date = day(2026, 1, 1)
        let end = day(2031, 1, 1)
        while date < end {
            let pool = WorldID.available(on: date, calendar: utc)
            #expect(pool.count >= 8, "the evergreens are always there")
            #expect(pool.contains { $0.isSeasonal })
            let pick = WorldID.ofDay(date, calendar: utc)
            #expect(pool.contains(pick))
            #expect(pick == WorldID.ofDay(date, calendar: utc))
            date = utc.date(byAdding: .day, value: 1, to: date)!
        }
    }

    @Test func theDailyWorldRotatesThroughMoreThanOneWorld() {
        var seen = Set<WorldID>()
        for offset in 0..<60 {
            seen.insert(WorldID.ofDay(utc.date(byAdding: .day, value: offset, to: day(2026, 5, 1))!, calendar: utc))
        }
        #expect(seen.count >= 4)
    }
}

// MARK: Resonance

@Suite struct ResonanceParsingTests {
    private func bundle(with text: String?) throws -> Bundle {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("kern-resonance-\(UUID().uuidString)")
        let worlds = root.appendingPathComponent("Worlds")
        try FileManager.default.createDirectory(at: worlds, withIntermediateDirectories: true)
        if let text {
            try text.write(to: worlds.appendingPathComponent("ocean.resonance.txt"),
                           atomically: true, encoding: .utf8)
        }
        return try #require(Bundle(path: root.path))
    }

    @Test func commentsBlanksAndMarkersParse() throws {
        let b = try bundle(with: "# header\n\ntide\n  Reef  \n*Kraken\n   \n# trailing\n*abyss\n")
        let r = Resonance.load(.ocean, bundle: b)
        #expect(r.common == ["tide", "reef"], "trimmed and lowercased")
        #expect(r.rare == ["kraken", "abyss"], "a star marks the rare tier")
        #expect(r.allWords == ["tide", "reef", "kraken", "abyss"])
        #expect(r.tier(of: "kraken") == .rare)
        #expect(r.tier(of: "tide") == .common)
        #expect(r.tier(of: "whale") == nil)
    }

    @Test func rareWinsWhenAWordIsListedInBothTiers() throws {
        let r = Resonance.load(.ocean, bundle: try bundle(with: "tide\n*tide\n"))
        #expect(r.tier(of: "tide") == .rare)
    }

    @Test func aMissingResourceYieldsAnEmptyVocabularyNotACrash() throws {
        let r = Resonance.load(.ocean, bundle: try bundle(with: nil))
        #expect(r.allWords.isEmpty)
        #expect(r.tier(of: "tide") == nil)
    }
}
