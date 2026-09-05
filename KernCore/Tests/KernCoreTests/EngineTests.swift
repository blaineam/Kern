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

    /// The DAWG shares subtrees between words, so a minimisation bug does not
    /// corrupt one entry — it invents a whole family of strings that `contains`
    /// waves through and the enumeration never produced. This pins the two
    /// halves to each other in both directions, which is the only way that
    /// class of bug ever shows up before a player finds a word nobody wrote.
    @Test func theDawgAcceptsExactlyWhatItEnumerates() {
        var enumerated = Set<String>()
        dict.enumerateWords(minLength: 3, maxLength: 15) { enumerated.insert($0) }
        #expect(enumerated.count == 119_383, "shipped word count — rebuild the DAWG deliberately")

        for word in enumerated {
            if !dict.contains(word) {
                Issue.record("enumerated but not accepted: \(word)")
                break
            }
        }

        // The other direction: nothing outside the enumeration may be accepted.
        // Mutating real words probes the neighbourhood where a shared-suffix
        // bug would leak, which random noise almost never reaches.
        var rng = SplitMix64(seed: 0x4B45_524E)  // "KERN"
        let pool = enumerated.sorted()
        var leaks = [String]()
        for _ in 0..<200_000 {
            var letters = Array(pool[Int(rng.next() % UInt64(pool.count))].utf8)
            let at = Int(rng.next() % UInt64(letters.count))
            letters[at] = 97 + UInt8(rng.next() % 26)
            let mutated = String(decoding: letters, as: UTF8.self)
            if dict.contains(mutated), !enumerated.contains(mutated) { leaks.append(mutated) }
        }
        #expect(leaks.isEmpty, "DAWG accepted strings it never enumerated: \(leaks.prefix(5))")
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
    @Test("QU words need a real U next to the Q")
    func quWordsNeedTheirOwnU() {
        // q u i t across the top row: adjacent, so the word is walkable.
        let withU = ChainPuzzle(size: 4, letters: Array("quitsarnolimpdge"), dictionary: dict)
        #expect(withU.isFindable("quit"))
        // Same letters, but the only u sits three rows below the q: not walkable.
        let apart = ChainPuzzle(size: 4, letters: Array("qitsarnolimpduge"), dictionary: dict)
        #expect(!apart.isFindable("quit"), "the q tile spells only q — the u has to be reachable")
    }

    /// Kern shipped Boggle's Qu die, where one tile spent two of a word's
    /// letters. It read as a bug to players and it is gone: a Q is a Q.
    @Test("a Q tile is one letter, like every other tile")
    func aQTileIsJustAQ() {
        #expect(ChainPuzzle.spelled("q") == "q", "a tile spends exactly one of a word's letters")
        #expect(ChainPuzzle.printed("q") == "Q", "and prints as a plain capital")
        #expect(ChainPuzzle.printed("k") == "K")
    }

    @Test func generationIsDeterministic() {
        let a = ChainPuzzle.generate(seed: 42, dictionary: dict)
        let b = ChainPuzzle.generate(seed: 42, dictionary: dict)
        #expect(a.letters == b.letters)
        #expect(a.parPoints == b.parPoints)
        #expect(a.parWords == b.parWords)
        #expect(a.letters != ChainPuzzle.generate(seed: 43, dictionary: dict).letters)
    }

    @Test func parIsReachableSubsetOfAllWords() {
        let board = ChainPuzzle.generate(seed: 7, dictionary: dict)
        let total = board.allWords.reduce(0) { $0 + Scoring.points(forLength: $1.count) }
        #expect(board.parPoints > 0)
        #expect(board.parPoints <= total)
    }

    /// Par is twenty-five strong words; reaching it takes a lot more than
    /// twenty-five finds, because a player collects the cheap ones. The clock
    /// is spent on finds, so `parWords` — not `parWordCount` — has to be the
    /// number that sets it.
    @Test func parWordsCountsFindsNotTheNominalTopSet() {
        for seed: UInt64 in [7, 42, 1_234, 99_999] {
            let board = ChainPuzzle.generate(seed: seed, dictionary: dict)
            #expect(board.parWords > 0)
            #expect(board.parWords >= ChainPuzzle.parWordCount,
                    "seed \(seed): par banked in fewer finds than it has words")
            #expect(board.parWords <= board.allWords.count)
            // Walking that many words in find order really does bank par.
            #expect(ChainPuzzle.findsToReach(board.parPoints, in: board.allWords,
                                             dictionary: dict) == board.parWords)
        }
    }

    @Test func parWordsIsDeterministic() {
        let a = ChainPuzzle.generate(seed: 4_242, dictionary: dict)
        let b = ChainPuzzle.generate(seed: 4_242, dictionary: dict)
        #expect(a.parWords == b.parWords)
        #expect(Scoring.parTime(forParWords: a.parWords)
            == Scoring.parTime(forParWords: b.parWords))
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
        #expect(a.starters == b.starters)
        #expect(a.parPoints == b.parPoints)
        #expect(a.bonusWords == b.bonusWords)
    }

    /// Literal boards, not just self-consistency. Selection walks dictionaries
    /// and sets whose iteration order is Hasher-seeded — a fresh seed every
    /// launch — so only pinned values prove the daily is the same puzzle in a
    /// second process on a second device. Regenerate deliberately with
    /// `swift run --package-path KernCore kern-variety --pin`.
    @Test func pinnedBoardsSurviveAFreshProcess() {
        func spelled(_ puzzle: WheelPuzzle) -> String {
            puzzle.placements
                .map { "\($0.word)@\($0.row),\($0.col)\($0.across ? "-" : "|")" }
                .joined(separator: " ")
        }
        #expect(spelled(WheelPuzzle.generate(seed: 5, world: .ocean, dictionary: dict))
            == "mailman@3,0- nail@1,2| mail@3,0| mama@0,5| main@3,4| lama@1,4- ana@6,3-")
        #expect(spelled(WheelPuzzle.generate(seed: 99, world: .library, dictionary: dict))
            == "chapter@2,0- reach@2,6| caper@0,3| are@4,2- era@4,4| her@6,6- ear@3,6-")
        #expect(spelled(WheelPuzzle.generate(seed: 12_345, world: .forest, dictionary: dict))
            == "canopy@2,2- copy@1,5| pony@4,2- any@0,7| pay@4,2| cap@0,6- nay@6,0-")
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

/// The variety contract. A board that is one long anchor over a bed of
/// three-letter words plays the same every time, and an hour of free play
/// turns into the same forty words — these bound both.
@Suite struct VarietyTests {
    /// Mirrors the app's `RecentWords.depth`.
    static let recentDepth = 4

    private static func sample(world: WorldID, seeds: Int) -> [WheelPuzzle] {
        (0..<seeds).map {
            WheelPuzzle.generate(
                seed: UInt64($0) &* 0x9E37_79B9_7F4A_7C15 &+ 1, world: world, dictionary: dict)
        }
    }

    /// One free-play sitting: consecutive boards, each steered away from the
    /// last few — exactly how `GameHostView` advances.
    private static func sitting(world: WorldID, boards: Int, seed: UInt64) -> [[String]] {
        var rng = SplitMix64(seed: seed)
        var clock: UInt64 = 1_790_000_000_000
        var window = [Set<String>]()
        var out = [[String]]()
        for _ in 0..<boards {
            let recent = window.reduce(into: Set<String>()) { $0.formUnion($1) }
            let puzzle = WheelPuzzle.generate(
                seed: clock, world: world, dictionary: dict, avoiding: recent)
            let words = puzzle.placements.map(\.word)
            out.append(words)
            window.append(Set(words))
            if window.count > recentDepth { window.removeFirst() }
            clock &+= 60_000 &+ (rng.next() % 150_000)
        }
        return out
    }

    @Test(arguments: [WorldID.ocean, .library, .desert, .snowfall])
    func gridsMixWordLengths(world: WorldID) {
        let puzzles = Self.sample(world: world, seeds: 10)
        let words = puzzles.flatMap { $0.placements.map(\.word) }
        let threes = Double(words.filter { $0.count <= 3 }.count) / Double(words.count)
        #expect(threes < 0.5, "\(world.rawValue): grid is still a bed of threes (\(threes))")
        let fours = words.filter { $0.count == 4 }.count
        #expect(fours > words.count / 8, "\(world.rawValue): four-letter words barely appear")
        for puzzle in puzzles {
            // The on-ramp survives the richer mix…
            #expect(puzzle.placements.filter { $0.word.count <= 4 }.count >= 2,
                    "\(world.rawValue): board lost its on-ramp")
            // …and tiles shrink to fit the box, so the box stays readable.
            #expect(puzzle.rows <= 11 && puzzle.cols <= 11,
                    "\(world.rawValue): \(puzzle.rows)x\(puzzle.cols) grid is too big to read")
        }
    }

    /// Pooled across worlds on purpose: a single world's anchors can be stingy
    /// with long sub-words (Library's are), and the contract is about what a
    /// player meets across a session, not what one vocabulary can guarantee.
    @Test func mostBoardsCarryALongWordBesidesTheAnchor() {
        let puzzles: [WheelPuzzle] = [WorldID.ocean, .library, .desert, .park, .river, .forest]
            .flatMap { Self.sample(world: $0, seeds: 8) }
        let withLong = puzzles.filter { $0.placements.dropFirst().contains { $0.word.count >= 5 } }
        #expect(Double(withLong.count) / Double(puzzles.count) >= 0.6,
                "only \(withLong.count) of \(puzzles.count) boards have a 5+ word besides the anchor")
    }

    @Test func aSittingDoesNotCircleTheSameWords() {
        let boards = Self.sitting(world: .ocean, boards: 20, seed: 0xBEEF)
        var tally = [String: Int]()
        for board in boards {
            for word in Set(board) { tally[word, default: 0] += 1 }
        }
        let worst = tally.max { $0.value < $1.value }
        #expect((worst?.value ?? 0) <= 5,
                "\(worst?.key ?? "-") showed up on \(worst?.value ?? 0) of 20 boards")
        let slots = boards.reduce(0) { $0 + $1.count }
        #expect(Double(tally.count) / Double(slots) >= 0.8,
                "a sitting of 20 reuses too much of its vocabulary")
        // Back-to-back boards are what a player notices most.
        for (previous, next) in zip(boards, boards.dropFirst()) {
            let shared = Set(previous).intersection(next)
            #expect(shared.count <= 2, "consecutive boards share \(shared.sorted())")
        }
    }

    @Test func searchSittingsRotateTheWorldVocabulary() {
        var window = [Set<String>]()
        var previous = [String]()
        for i in 0..<12 {
            let recent = window.reduce(into: Set<String>()) { $0.formUnion($1) }
            let puzzle = SearchPuzzle.generate(
                seed: UInt64(i) &* 0x9E37_79B9_7F4A_7C15 &+ 7, world: .ocean,
                dictionary: dict, avoiding: recent)
            let words = puzzle.placements.map(\.word)
            #expect(Set(words).intersection(previous).isEmpty,
                    "search board \(i) repeats the one before it")
            previous = words
            window.append(Set(words))
            if window.count > Self.recentDepth { window.removeFirst() }
        }
    }

    /// Steering is still a pure function of its inputs — the free-play seed
    /// plus what the player just saw.
    @Test func steeringStaysDeterministic() {
        let recent: Set<String> = ["are", "sea", "eat", "herring", "otter"]
        let a = WheelPuzzle.generate(seed: 4_242, world: .ocean, dictionary: dict, avoiding: recent)
        let b = WheelPuzzle.generate(seed: 4_242, world: .ocean, dictionary: dict, avoiding: recent)
        #expect(a.placements == b.placements)
        #expect(a.starters == b.starters)
        let s1 = SearchPuzzle.generate(seed: 4_242, world: .ocean, dictionary: dict, avoiding: recent)
        let s2 = SearchPuzzle.generate(seed: 4_242, world: .ocean, dictionary: dict, avoiding: recent)
        #expect(s1.placements == s2.placements)
        #expect(s1.letters == s2.letters)
    }

    /// The daily contract: no player's history can reach it. `Daily.board`
    /// takes no recency at all, and the same day yields the same board.
    @Test func dailiesAreUntouchedByAnyHistory() {
        for mode in GameMode.allCases {
            let a = Daily.board(mode: mode, day: fixedDay, dictionary: dict, calendar: utcCalendar)
            let b = Daily.board(mode: mode, day: fixedDay, dictionary: dict, calendar: utcCalendar)
            #expect(Daily.shownWords(a) == Daily.shownWords(b))
            #expect(a.parPoints == b.parPoints)
            #expect(a.world == b.world)
        }
        // An empty history is the same board as no history: free play and the
        // daily generator can never drift apart on the shared seed.
        let plain = WheelPuzzle.generate(seed: 777, world: .ocean, dictionary: dict)
        let empty = WheelPuzzle.generate(seed: 777, world: .ocean, dictionary: dict, avoiding: [])
        #expect(plain.placements == empty.placements)
    }
}

@Suite struct CommonWordTests {
    /// Every word the game accepts must be a word the player can look up. UNS
    /// and OXES are legal ENABLE plays with no dictionary entry at all; BANI is
    /// in the dictionary only as the plural of a Romanian coin. All three
    /// taught a player nothing and read as invented.
    @Test func everyAcceptedWordIsOneAPlayerCanLookUp() {
        for arcana in ["uns", "oxes", "aal", "gox", "kue", "zek", "bani"] {
            #expect(!dict.contains(arcana), "\(arcana) has no useful entry — never accept it")
            #expect(!dict.isCommon(arcana), "\(arcana) must never be required either")
        }
        // Rarity is not the test — lookability is. EDH, AIT and CWM are just as
        // obscure as the words above and stay playable, because a player who
        // taps one gets a real entry back.
        for rare in ["edh", "ait", "cwm", "khat", "pesos", "oxen", "banning", "quixotic"] {
            #expect(dict.contains(rare), "\(rare) is defined — keep accepting it")
        }
    }

    @Test func acceptanceStaysBroaderThanSuggestion() {
        #expect(dict.contains("khat"), "rare but defined — still ACCEPTED, finding it scores")
        #expect(!dict.isCommon("khat"), "…but the game never requires or suggests it")
        #expect(dict.isCommon("the"))
        #expect(dict.isCommon("ocean"))
        #expect(dict.isCommon("rain"), "an ordinary word stays requirable")
        #expect((dict.commonRank(of: "the") ?? .max) < (dict.commonRank(of: "ocean") ?? .max),
                "rank order follows everyday frequency")
    }

    /// The suggestion gate is a subset of acceptance. If it ever stops being
    /// one, a hint can point at a word the board will then refuse.
    @Test func everySuggestibleWordIsAcceptable() {
        var checked = 0
        dict.enumerateWords(minLength: 3, maxLength: 15) { word in
            if dict.isCommon(word) { checked += 1 }
        }
        #expect(checked > 20_000, "the common list should be almost entirely playable")
        for word in ["rain", "ocean", "banning", "harbor"] {
            #expect(dict.isCommon(word) && dict.contains(word))
        }
    }

    /// A proper noun is not vocabulary: the corpus is film dialogue, so it is
    /// thick with PARIS and JERRY. They stay playable; a crossword slot never
    /// demands a surname.
    @Test func properNounsAreNeverRequired() {
        for name in ["paris", "jerry", "texas", "monsieur", "berlin"] {
            #expect(!dict.isCommon(name), "\(name) is a proper noun — never require it")
        }
        #expect(dict.isCommon("god"), "…but a lowercase word shadowed by one still counts")
        #expect(dict.isCommon("goes"))
        #expect(dict.isCommon("banks"))
    }

    /// Short words carry the corpus noise: MAS, MIS, RES, ORA all sit past
    /// rank 15,000. Longer words hold up, so the cap is on length, not rank.
    @Test func theShortTailIsCappedButTheOnRampSurvives() {
        for noise in ["mas", "mis", "res", "ora", "als", "ems", "ins", "sos"] {
            #expect(!dict.isCommon(noise), "\(noise) reads as noise — never require it")
        }
        var shorts = 0
        dict.enumerateWords(minLength: 3, maxLength: 3) { if dict.isCommon($0) { shorts += 1 } }
        #expect(shorts >= 400, "wheel grids still need a three-letter on-ramp pool")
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
        #expect(Scoring.score(earnedPoints: 10, parPoints: 0, parWords: 8, elapsed: 0) == 0)
        #expect(Scoring.score(earnedPoints: 0, parPoints: 40, parWords: 8, elapsed: 10) == 0)
        // Perfect + instant = the absolute ceiling, identical for every mode.
        #expect(Scoring.score(earnedPoints: 40, parPoints: 40, parWords: 8, elapsed: 0) == 11_000)
        // Perfect but slower than par time: full quality, no speed bonus.
        let slow = Scoring.parTime(forParWords: 8) + 1
        #expect(Scoring.score(earnedPoints: 40, parPoints: 40, parWords: 8, elapsed: slow) == 10_000)
        // Bonus words can push earned past par; the ceiling holds.
        #expect(Scoring.score(earnedPoints: 400, parPoints: 40, parWords: 8, elapsed: 0) == 11_000)
    }

    @Test("the clock is spent per word, and more work buys more of it")
    func parTimeGrowsWithTheWorkParAsksFor() {
        #expect(Scoring.parTime(forParWords: 8) < Scoring.parTime(forParWords: 40))
        // A warm-up every board gets, plus a flat allowance per find.
        #expect(Scoring.parTime(forParWords: 0) == Scoring.warmUpSeconds)
        #expect(Scoring.parTime(forParWords: 10)
            == Scoring.warmUpSeconds + 10 * Scoring.secondsPerParWord)
        // Equal seconds per word of par is the whole point: two boards that ask
        // for the same number of finds get the same clock, whatever the words
        // are worth in points.
        #expect(Scoring.parTime(forParWords: 8) == Scoring.parTime(forParWords: 8))
    }

    @Test("reaching par slowly must not score what reaching par quickly scores")
    func speedSeparatesTwoPerfectRuns() {
        // The reported bug, as an assertion: at par, only the clock can tell
        // two players apart, so it had better still be running.
        for words in [7, 8, 25, 44, 61] {
            let par = words * 2
            let budget = Scoring.parTime(forParWords: words)
            let quick = Scoring.score(earnedPoints: par, parPoints: par,
                                      parWords: words, elapsed: budget * 0.4)
            let slow = Scoring.score(earnedPoints: par, parPoints: par,
                                     parWords: words, elapsed: budget * 0.9)
            #expect(quick > slow, "par at \(words) words does not reward speed")
            #expect(slow > Scoring.qualityMax, "no bonus left at 90% of the clock")
            #expect(quick <= Scoring.qualityMax + Scoring.speedBonusMax)
        }
    }

    @Test("no mode can be farmed past the shared ceiling")
    func ceilingHoldsForEveryBoardShape() {
        for words in [1, 7, 8, 25, 44, 120] {
            for earned in [0, 5, 40, 400] {
                for elapsed in [0.0, 1, 200, 5_000] {
                    let score = Scoring.score(earnedPoints: earned, parPoints: 40,
                                              parWords: words, elapsed: elapsed)
                    #expect(score >= 0)
                    #expect(score <= Scoring.qualityMax + Scoring.speedBonusMax)
                }
            }
        }
    }

    /// The bug this file exists to prevent coming back: a competent player who
    /// reaches par must not be stamped 10,000 in ANY mode. "Competent" is one
    /// find every twelve seconds — brisk, but nothing like a record attempt.
    @Test(arguments: GameMode.allCases)
    func aCompetentSolveEarnsSpeedInEveryMode(mode: GameMode) {
        let board = Daily.board(mode: mode, day: fixedDay, dictionary: dict,
                                calendar: utcCalendar)
        let finds = mode == .chain
            ? ChainPuzzle.findsToReach(board.parPoints, in: board.chain!.allWords,
                                       dictionary: dict)
            : board.parWords
        let score = Scoring.score(
            earnedPoints: board.parPoints, parPoints: board.parPoints,
            parWords: board.parWords, elapsed: Double(finds) * 12)
        #expect(score > Scoring.qualityMax,
                "\(mode.rawValue) stamps \(score) — the speed bonus is unreachable")
        #expect(score <= Scoring.qualityMax + Scoring.speedBonusMax)
    }

    /// Every mode gets the same clock per unit of work. Without this, one mode
    /// can be farmed for scores the others cannot reach.
    @Test func everyModeGetsComparableSecondsPerWord() {
        var budgets = [GameMode: Double]()
        for mode in GameMode.allCases {
            let board = Daily.board(mode: mode, day: fixedDay, dictionary: dict,
                                    calendar: utcCalendar)
            let finds = mode == .chain
                ? ChainPuzzle.findsToReach(board.parPoints, in: board.chain!.allWords,
                                           dictionary: dict)
                : board.parWords
            #expect(finds > 0)
            budgets[mode] = Scoring.parTime(forParWords: board.parWords) / Double(finds)
        }
        let tightest = budgets.values.min() ?? 0
        let loosest = budgets.values.max() ?? 0
        #expect(tightest > 0)
        #expect(loosest / tightest < 1.5,
                "speed pressure is not comparable across modes: \(budgets)")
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

/// The clock is half of every score, so what it does and does not count is a
/// fairness rule, not an implementation detail. These are the properties the
/// wall-clock version broke: it charged for the time a player spent taking a
/// phone call, reading a notification, or not holding the phone at all.
@Suite struct PlayClockTests {
    private static let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ seconds: TimeInterval) -> Date {
        Self.t0.addingTimeInterval(seconds)
    }

    @Test("elapsed counts play, and only play")
    func elapsedExcludesPausedIntervals() {
        var clock = PlayClock(startedAt: at(0))
        #expect(clock.elapsed(at: at(30)) == 30)

        clock.pause(for: .away, at: at(30))
        #expect(clock.isPaused)
        #expect(!clock.isRunning)
        // Twenty minutes in another app cost the player nothing.
        #expect(clock.elapsed(at: at(1_230)) == 30)

        clock.resume(from: .away, at: at(1_230))
        #expect(clock.isRunning)
        #expect(clock.elapsed(at: at(1_260)) == 60)
    }

    @Test("two reasons to be paused need two reasons to resume")
    func reasonsStack() {
        var clock = PlayClock(startedAt: at(0))
        clock.pause(for: .player, at: at(10))
        clock.pause(for: .away, at: at(12))
        clock.resume(from: .away, at: at(100))
        // Coming back from the app switcher must not undo a deliberate pause.
        #expect(clock.isPaused)
        #expect(clock.elapsed(at: at(500)) == 10)
        clock.resume(from: .player, at: at(500))
        #expect(clock.isRunning)
        #expect(clock.elapsed(at: at(505)) == 15)
    }

    @Test("pausing and resuming twice changes nothing")
    func pauseAndResumeAreIdempotent() {
        var clock = PlayClock(startedAt: at(0))
        clock.pause(for: .player, at: at(10))
        clock.pause(for: .player, at: at(90))
        #expect(clock.elapsed(at: at(90)) == 10)
        clock.resume(from: .player, at: at(90))
        clock.resume(from: .player, at: at(120))
        #expect(clock.elapsed(at: at(100)) == 20)
    }

    /// The whole point, stated as the scoring contract: an interrupted run and
    /// an uninterrupted one that played for the same number of seconds are
    /// worth exactly the same. Pausing can never buy a score continuous play
    /// could not reach.
    @Test("a run paused for an hour scores what the same play time scores")
    func pausingCannotChangeAScore() {
        var interrupted = PlayClock(startedAt: at(0))
        interrupted.pause(for: .away, at: at(45))
        interrupted.resume(from: .away, at: at(3_645))   // an hour on a phone call
        interrupted.pause(for: .player, at: at(3_690))
        interrupted.resume(from: .player, at: at(7_290)) // an hour of thinking, board hidden
        interrupted.stop(at: at(7_320))

        let straight = PlayClock(startedAt: at(0))
        let played = straight.elapsed(at: at(120))
        #expect(interrupted.elapsed(at: at(9_999)) == played)

        for words in [7, 8, 25, 44] {
            let par = words * 2
            #expect(
                Scoring.score(earnedPoints: par, parPoints: par, parWords: words,
                              elapsed: interrupted.elapsed(at: at(9_999)))
                == Scoring.score(earnedPoints: par, parPoints: par, parWords: words,
                                 elapsed: played))
        }
    }

    /// Pausing may only ever remove seconds from a running total. Whatever the
    /// pattern of pauses, elapsed time never goes backwards and never exceeds
    /// the wall time the board was open — so a score can only sit between the
    /// two, never above the instant-solve ceiling.
    @Test("elapsed never runs backwards and never outruns the wall clock")
    func elapsedIsBoundedAndMonotonic() {
        var clock = PlayClock(startedAt: at(0))
        var last: TimeInterval = 0
        var ran = false
        for step in 0..<90 {
            let second = Double(step) * 7
            // Alternate pause / resume, switching which reason holds it, so
            // the clock genuinely runs between the stretches it sits out.
            let reason: PlayClock.Reasons = step % 4 < 2 ? .away : .player
            if step.isMultiple(of: 2) {
                clock.pause(for: reason, at: at(second))
            } else {
                clock.resume(from: reason, at: at(second))
                ran = true
            }
            let elapsed = clock.elapsed(at: at(second))
            #expect(elapsed >= last, "elapsed went backwards at \(second)s")
            #expect(elapsed <= second, "elapsed outran the wall clock at \(second)s")
            last = elapsed
        }
        #expect(ran)
        #expect(last > 0, "the clock never actually ran")
    }

    @Test("a finished clock stays finished")
    func stoppedClockNeverRestarts() {
        var clock = PlayClock(startedAt: at(0))
        clock.stop(at: at(90))
        #expect(clock.elapsed(at: at(90)) == 90)
        // The completion card is still up while the app goes inactive and
        // comes back; a solved board's timer must not start ticking again.
        clock.pause(for: .away, at: at(100))
        clock.resume(from: .away, at: at(160))
        #expect(!clock.isRunning)
        #expect(clock.elapsed(at: at(5_000)) == 90)
    }

    @Test("a backwards device clock freezes time rather than refunding it")
    func backwardsJumpsAreClamped() {
        var clock = PlayClock(startedAt: at(100))
        #expect(clock.elapsed(at: at(40)) == 0)
        clock.pause(for: .player, at: at(40))
        #expect(clock.elapsed(at: at(40)) == 0)
        clock.resume(from: .player, at: at(40))
        #expect(clock.elapsed(at: at(70)) == 30)
    }

    @Test("restoring picks up banked time instead of restarting it")
    func restoreResumesFromBankedTime() {
        let restored = PlayClock(played: 240, startedAt: at(0))
        #expect(restored.elapsed(at: at(0)) == 240)
        #expect(restored.elapsed(at: at(60)) == 300)
        // Restoring paused keeps the reading frozen until something resumes it.
        let held = PlayClock(played: 240, startedAt: nil)
        #expect(!held.isRunning)
        #expect(held.elapsed(at: at(10_000)) == 240)
    }
}
