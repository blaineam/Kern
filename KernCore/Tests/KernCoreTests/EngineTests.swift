import Foundation
import Testing
@testable import KernCore

private let dict = try! WordDictionary()

private var utcCalendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private let fixedDay = Date(timeIntervalSince1970: 1_790_000_000)

@Suite struct DictionaryTests {
    @Test func membership() {
        #expect(dict.contains("kern"))
        #expect(dict.contains("kerning"))
        #expect(dict.contains("ligature"))
        #expect(!dict.contains("keming"))  // the joke stays a joke
        #expect(!dict.contains(""))
        #expect(!dict.contains("zzzzzz"))
        #expect(!dict.contains("Kern"))    // engine is lowercase-only by contract
    }

    @Test func cursorWalkSpellsWords() {
        var cursor = dict.rootCursor
        for letter in "kern".unicodeScalars {
            guard let next = dict.advance(cursor, letter: UInt8(letter.value - 97)) else {
                Issue.record("walk broke at \(letter)")
                return
            }
            cursor = next
        }
        #expect(cursor.isWord)
    }

    @Test func enumerationRespectsLengthBand() {
        var count = 0
        dict.enumerateWords(minLength: 3, maxLength: 3) { word in
            count += 1
            #expect(word.count == 3)
        }
        #expect(count > 500)
    }

    @Test func multisetSolving() {
        let words = dict.words(fromLetters: Array("kerning"))
        #expect(words.contains("kern"))
        #expect(words.contains("ring"))
        #expect(words.contains("reign"))
        #expect(words.contains("kerning"))
        // Two n's available, only one r: no word may need two r's.
        #expect(!words.contains { word in word.filter { $0 == "r" }.count > 1 })
    }
}

@Suite struct SeedTests {
    @Test func deterministicAcrossCalls() {
        let a = DailySeed.seed(mode: .chain, day: fixedDay, calendar: utcCalendar)
        let b = DailySeed.seed(mode: .chain, day: fixedDay, calendar: utcCalendar)
        #expect(a == b)
    }

    @Test func distinctAcrossModesAndDays() {
        let chain = DailySeed.seed(mode: .chain, day: fixedDay, calendar: utcCalendar)
        let wheel = DailySeed.seed(mode: .wheel, day: fixedDay, calendar: utcCalendar)
        let nextDay = DailySeed.seed(mode: .chain, day: fixedDay.addingTimeInterval(86_400), calendar: utcCalendar)
        #expect(chain != wheel)
        #expect(chain != nextDay)
    }
}

@Suite struct ChainTests {
    @Test func solverFindsAdjacentPaths() {
        let board = ChainPuzzle(size: 4, letters: Array("ketsarnolimpduge"), dictionary: dict)
        #expect(board.isFindable("kern"))   // k(0,0) e(0,1) r(1,1) n(1,2)
        #expect(board.isFindable("rent"))
        #expect(board.isFindable("kerns"))  // …s(0,3) sits diagonal to the n
        #expect(!board.isFindable("kegs"))  // no g anywhere near the e
        #expect(board.parPoints > 0)
    }

    @Test func quTilePlaysAsQu() {
        let board = ChainPuzzle(size: 4, letters: Array("qitsarnolimpduge"), dictionary: dict)
        #expect(board.isFindable("quit"))   // q spells "qu"
    }

    @Test func generationIsDeterministic() {
        let a = ChainPuzzle.generate(seed: 42, dictionary: dict)
        let b = ChainPuzzle.generate(seed: 42, dictionary: dict)
        #expect(a.letters == b.letters)
        #expect(a.parPoints == b.parPoints)
        #expect(a.letters != ChainPuzzle.generate(seed: 43, dictionary: dict).letters)
    }

    @Test func parIsReachableSubsetOfAllWords() {
        let board = ChainPuzzle.generate(seed: 7, dictionary: dict)
        let total = board.allWords.reduce(0) { $0 + Scoring.points(forLength: $1.count) }
        #expect(board.parPoints > 0)
        #expect(board.parPoints <= total)
    }
}

@Suite struct WheelTests {
    @Test func puzzleInvariants() {
        let puzzle = WheelPuzzle.generate(seed: 99, dictionary: dict)
        #expect(puzzle.wheelLetters.count >= 6)
        #expect(!puzzle.placements.isEmpty)
        #expect(puzzle.parPoints > 0)

        var counts = [Character: Int]()
        for ch in puzzle.wheelLetters { counts[ch, default: 0] += 1 }
        for placement in puzzle.placements {
            #expect(dict.contains(placement.word))
            var need = [Character: Int]()
            for ch in placement.word { need[ch, default: 0] += 1 }
            for (ch, n) in need {
                #expect(counts[ch, default: 0] >= n, "\(placement.word) not buildable from wheel")
            }
        }
        for bonus in puzzle.bonusWords.prefix(20) {
            #expect(dict.contains(bonus))
        }
    }

    @Test func gridIsConsistentCrossword() {
        let puzzle = WheelPuzzle.generate(seed: 12345, dictionary: dict)
        var grid = [String: Character]()
        var directions = [String: Set<Bool>]()
        for p in puzzle.placements {
            #expect(p.row >= 0 && p.col >= 0)
            for (i, ch) in p.word.enumerated() {
                let key = p.across ? "\(p.row):\(p.col + i)" : "\(p.row + i):\(p.col)"
                if let existing = grid[key] {
                    #expect(existing == ch, "conflicting crossing at \(key)")
                    #expect(directions[key]?.contains(p.across) != true, "colinear overlap at \(key)")
                }
                grid[key] = ch
                directions[key, default: []].insert(p.across)
            }
        }
    }

    @Test func generationIsDeterministic() {
        let a = WheelPuzzle.generate(seed: 5, dictionary: dict)
        let b = WheelPuzzle.generate(seed: 5, dictionary: dict)
        #expect(a.wheelLetters == b.wheelLetters)
        #expect(a.placements == b.placements)
    }

    @Test(arguments: [UInt64(3), 99, 12345, 777, 424242])
    func gridsCarryAnOnRamp(seed: UInt64) {
        // The user-facing difficulty contract: every wheel crossword includes
        // short words, not just the long anchors.
        let puzzle = WheelPuzzle.generate(seed: seed, dictionary: dict)
        let shorts = puzzle.placements.filter { $0.word.count <= 4 }
        #expect(shorts.count >= 2, "seed \(seed): grid lacks 3–4 letter on-ramp words")
    }
}

@Suite struct CommonWordTests {
    @Test func acceptanceStaysBroadButSuggestionsStayFriendly() {
        #expect(dict.contains("edh"), "arcana still ACCEPTED — finding it scores")
        #expect(!dict.isCommon("edh"), "…but the game never requires or suggests it")
        #expect(dict.isCommon("the"))
        #expect(dict.isCommon("ocean"))
        #expect((dict.commonRank(of: "the") ?? .max) < (dict.commonRank(of: "ocean") ?? .max),
                "rank order follows everyday frequency")
    }

    @Test func wheelCrosswordsNeverRequireArcana() {
        for seed: UInt64 in 1...12 {
            let puzzle = WheelPuzzle.generate(seed: seed, world: .ocean, dictionary: dict)
            for placement in puzzle.placements {
                #expect(dict.isCommon(placement.word),
                        "seed \(seed) placed arcana: \(placement.word)")
            }
        }
    }

    @Test func themedWheelsStayDeterministicAndAnchorThemedWhenPossible() {
        var themedBases = 0
        let ocean = Resonance.load(.ocean).allWords
        for seed: UInt64 in 1...10 {
            let a = WheelPuzzle.generate(seed: seed, world: .ocean, dictionary: dict)
            let b = WheelPuzzle.generate(seed: seed, world: .ocean, dictionary: dict)
            #expect(a.placements == b.placements, "seed \(seed) must not wobble")
            if ocean.contains(a.placements[0].word) { themedBases += 1 }
        }
        #expect(themedBases >= 1, "ocean wheels should anchor on ocean words sometimes")
    }
}

@Suite struct WheelStarterTests {
    @Test func startersAreDeterministicAndTruthful() {
        for seed: UInt64 in [3, 41, 977] {
            let a = WheelPuzzle.generate(seed: seed, dictionary: dict)
            let b = WheelPuzzle.generate(seed: seed, dictionary: dict)
            #expect(a.starters == b.starters, "seed \(seed) starters must not wobble")

            // Every starter letter must be exactly what the grid holds there.
            var grid = [WheelGridPoint: Character]()
            for placement in a.placements {
                for (offset, letter) in placement.word.enumerated() {
                    let point = placement.across
                        ? WheelGridPoint(row: placement.row, col: placement.col + offset)
                        : WheelGridPoint(row: placement.row + offset, col: placement.col)
                    grid[point] = letter
                }
            }
            #expect(a.starters.count >= 2, "seed \(seed): the board never starts cold")
            #expect(a.starters.count <= 3)
            #expect(Set(a.starters.map { WheelGridPoint(row: $0.row, col: $0.col) }).count
                == a.starters.count, "starter cells never overlap")
            for starter in a.starters {
                #expect(grid[WheelGridPoint(row: starter.row, col: starter.col)] == starter.letter,
                        "seed \(seed): starter must match the solution grid")
            }
        }
    }
}

private struct WheelGridPoint: Hashable {
    let row: Int
    let col: Int
}

@Suite struct SearchTests {
    @Test func placementsSitInTheGrid() {
        let puzzle = SearchPuzzle.generate(seed: 31, world: .ocean, dictionary: dict)
        let resonance = Resonance.load(.ocean)
        #expect(puzzle.placements.count >= 4)
        #expect(puzzle.parPoints > 0)
        for p in puzzle.placements {
            #expect(resonance.allWords.contains(p.word))
            for (i, ch) in p.word.enumerated() {
                let r = p.row + p.dr * i, c = p.col + p.dc * i
                #expect(r >= 0 && r < puzzle.size && c >= 0 && c < puzzle.size)
                #expect(puzzle.letters[r * puzzle.size + c] == ch)
            }
        }
    }

    @Test func generationIsDeterministic() {
        let a = SearchPuzzle.generate(seed: 8, world: .forest, dictionary: dict)
        let b = SearchPuzzle.generate(seed: 8, world: .forest, dictionary: dict)
        #expect(a.letters == b.letters)
        #expect(a.placements == b.placements)
    }
}

@Suite struct ScoringTests {
    @Test func pointsTable() {
        #expect(Scoring.points(forLength: 2) == 0)
        #expect(Scoring.points(forLength: 3) == 1)
        #expect(Scoring.points(forLength: 5) == 2)
        #expect(Scoring.points(forLength: 7) == 5)
        #expect(Scoring.points(forLength: 12) == 11)
    }

    @Test func fairnessFormula() {
        #expect(Scoring.score(earnedPoints: 10, parPoints: 0, elapsed: 0) == 0)
        #expect(Scoring.score(earnedPoints: 0, parPoints: 40, elapsed: 10) == 0)
        // Perfect + instant = the absolute ceiling, identical for every mode.
        #expect(Scoring.score(earnedPoints: 40, parPoints: 40, elapsed: 0) == 11_000)
        // Perfect but slower than par time: full quality, no speed bonus.
        let slow = Scoring.parTime(forParPoints: 40) + 1
        #expect(Scoring.score(earnedPoints: 40, parPoints: 40, elapsed: slow) == 10_000)
        // Bonus words can push earned past par; the ceiling holds.
        #expect(Scoring.score(earnedPoints: 400, parPoints: 40, elapsed: 0) == 11_000)
    }
}

@Suite struct ResonanceTests {
    @Test(arguments: WorldID.allCases)
    func worldLoadsAndIsFullyPlayable(world: WorldID) {
        let resonance = Resonance.load(world)
        #expect(resonance.common.count >= 40, "\(world.rawValue) too thin")
        #expect(!resonance.rare.isEmpty)
        for word in resonance.allWords {
            #expect(dict.contains(word), "\(world.rawValue) resonance word not playable: \(word)")
        }
    }
}

@Suite struct SeasonTests {
    private func date(_ month: Int, _ day: Int) -> Date {
        utcCalendar.date(from: DateComponents(year: 2026, month: month, day: day))!
    }

    @Test func windowsOpenAndClose() {
        #expect(WorldID.halloween.isAvailable(on: date(10, 20), calendar: utcCalendar))
        #expect(!WorldID.halloween.isAvailable(on: date(7, 4), calendar: utcCalendar))
        #expect(WorldID.autumn.isAvailable(on: date(10, 20), calendar: utcCalendar))
        #expect(WorldID.snowfall.isAvailable(on: date(12, 25), calendar: utcCalendar))
        #expect(!WorldID.snowfall.isAvailable(on: date(12, 27), calendar: utcCalendar))
        // Midnight wraps the year boundary.
        #expect(WorldID.midnight.isAvailable(on: date(12, 31), calendar: utcCalendar))
        #expect(WorldID.midnight.isAvailable(on: date(1, 3), calendar: utcCalendar))
        #expect(!WorldID.midnight.isAvailable(on: date(6, 15), calendar: utcCalendar))
        // Evergreens never close.
        #expect(WorldID.ocean.isAvailable(on: date(7, 4), calendar: utcCalendar))
    }

    @Test func everyDayOfTheYearHasASeason() {
        // The whole point of the expanded calendar: no dead months.
        for month in 1...12 {
            let pool = WorldID.available(on: date(month, 15), calendar: utcCalendar)
            #expect(pool.contains { $0.isSeasonal }, "month \(month) has no seasonal world")
        }
    }

    @Test func summerAndTheFourthOverlap() {
        let pool = WorldID.available(on: date(7, 4), calendar: utcCalendar)
        #expect(pool.contains(.summer))
        #expect(pool.contains(.fourthofjuly))
        #expect(!pool.contains(.winter))
    }

    @Test func easterMovesAndTheWindowFollows() {
        // Meeus computus spot-checks.
        #expect(WorldID.easterSunday(year: 2026) == (4, 5))
        #expect(WorldID.easterSunday(year: 2025) == (4, 20))
        #expect(WorldID.easterSunday(year: 2027) == (3, 28))
        // 2026 window: Mar 22 through Apr 12.
        #expect(WorldID.easter.isAvailable(on: date(3, 22), calendar: utcCalendar))
        #expect(WorldID.easter.isAvailable(on: date(4, 5), calendar: utcCalendar))
        #expect(WorldID.easter.isAvailable(on: date(4, 12), calendar: utcCalendar))
        #expect(!WorldID.easter.isAvailable(on: date(4, 13), calendar: utcCalendar))
        #expect(!WorldID.easter.isAvailable(on: date(7, 4), calendar: utcCalendar))
    }

    @Test func worldOfDayComesFromTheAvailablePool() {
        for (month, day) in [(7, 4), (10, 20), (12, 25), (12, 31), (1, 2)] {
            let d = date(month, day)
            let pool = WorldID.available(on: d, calendar: utcCalendar)
            #expect(pool.contains(WorldID.ofDay(d, calendar: utcCalendar)))
        }
    }
}

@Suite struct DailyTests {
    @Test func boardsPairWithWorldOfDay() {
        let board = Daily.board(mode: .search, day: fixedDay, dictionary: dict, calendar: utcCalendar)
        #expect(board.world == WorldID.ofDay(fixedDay, calendar: utcCalendar))
        #expect(board.search != nil)
        #expect(board.parPoints > 0)
    }

    @Test func allModesProduceBoards() {
        for mode in GameMode.allCases {
            let board = Daily.board(mode: mode, day: fixedDay, dictionary: dict, calendar: utcCalendar)
            #expect(board.mode == mode)
            #expect(board.parPoints > 0, "empty \(mode.rawValue) board")
        }
    }
}

@Suite struct FamilyFriendlyTests {
    @Test func vulgarWordsAreNeverAccepted() {
        // The user-facing guarantee: these submit as "Not a word".
        for word in ["ass", "asses", "arse", "shit", "damn", "sexy", "fart",
                     "butt", "crap", "turd", "nude", "piss"] {
            #expect(!dict.contains(word), "\(word) must not be playable")
        }
        // Innocent neighbors survive the sweeps.
        for word in ["pass", "class", "grass", "bass", "butted", "butter",
                     "assess", "massive", "sextet", "sexton", "shell"] {
            #expect(dict.contains(word), "\(word) must stay playable")
        }
    }

    @Test func screenReadsEveryLineBothWays() {
        // "ssa" up a column reads "ass" downward-reversed.
        let grid = Array("sxx sxx axx".replacingOccurrences(of: " ", with: ""))
        #expect(BoardScreen.firstViolation(size: 3, letters: grid) == "ass")
        let clean = Array("kernlighturep")
        #expect(BoardScreen.firstViolation(size: 3, letters: Array(clean.prefix(9))) == nil)
    }

    @Test func generatedBoardsNeverDisplayFlaggedStrings() {
        for seed: UInt64 in 1...30 {
            let chain = ChainPuzzle.generate(seed: seed, dictionary: dict)
            #expect(BoardScreen.firstViolation(
                size: chain.size, letters: chain.letters, spell: ChainPuzzle.spelled) == nil,
                "chain seed \(seed)")
            let search = SearchPuzzle.generate(seed: seed, world: .ocean, dictionary: dict)
            #expect(BoardScreen.firstViolation(
                size: search.size, letters: search.letters) == nil,
                "search seed \(seed)")
        }
    }

    @Test func screeningStaysDeterministic() {
        let a = ChainPuzzle.generate(seed: 99, dictionary: dict)
        let b = ChainPuzzle.generate(seed: 99, dictionary: dict)
        #expect(a.letters == b.letters)
        let s1 = SearchPuzzle.generate(seed: 99, world: .forest, dictionary: dict)
        let s2 = SearchPuzzle.generate(seed: 99, world: .forest, dictionary: dict)
        #expect(s1.letters == s2.letters)
        #expect(s1.placements == s2.placements)
    }
}
