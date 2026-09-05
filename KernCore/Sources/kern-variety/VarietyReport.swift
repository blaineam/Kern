import Foundation
import KernCore

/// Variety report: measures how repetitive Kern's generated boards feel across
/// a large sample of seeds, worlds, a simulated sitting, and a run of dailies.
///
///     swift run --package-path KernCore kern-variety
///     swift run --package-path KernCore kern-variety --mode wheel --seeds 40
///
/// Every number is a player-felt property: what lengths the grid asks for,
/// which words keep coming back, and how much of a twenty-board sitting is
/// words you already saw earlier in that same sitting.
@main
struct VarietyReport {
    struct Options {
        var seedsPerWorld = 60
        var runLength = 20
        var runCount = 40
        var top = 15
        var modes: Set<String> = ["wheel", "search", "chain"]
        var showGrids = true
        /// Sittings model the app: each "Next puzzle" steers away from the
        /// board it replaces. `--no-recency` measures the seed alone.
        var recency = true
    }

    /// One board reduced to the words a player actually reads off it.
    struct Board {
        let words: [String]
        /// Every word the generator could legally have shown instead.
        let available: Set<String>
        let par: Int
        /// How many finds par asks for — what the par clock is spent on.
        let parWords: Int
        /// Everyday-frequency rank of each shown word (0 = most common).
        let ranks: [Int]
        /// Wheel only: the crossword's bounding box, which the tiles must fit.
        var rows = 0
        var cols = 0
    }

    static func main() throws {
        var options = Options()
        var args = Array(CommandLine.arguments.dropFirst())
        while let flag = args.first {
            args.removeFirst()
            func value() -> String {
                guard let v = args.first else {
                    FileHandle.standardError.write(Data("missing value for \(flag)\n".utf8))
                    exit(2)
                }
                args.removeFirst()
                return v
            }
            switch flag {
            case "--seeds": options.seedsPerWorld = Int(value()) ?? options.seedsPerWorld
            case "--run-length": options.runLength = Int(value()) ?? options.runLength
            case "--runs": options.runCount = Int(value()) ?? options.runCount
            case "--top": options.top = Int(value()) ?? options.top
            case "--no-grids": options.showGrids = false
            case "--no-recency": options.recency = false
            case "--pin":
                try pin()
                return
            case "--mode":
                let v = value()
                options.modes = v == "all"
                    ? ["wheel", "search", "chain"]
                    : Set(v.split(separator: ",").map(String.init))
            case "--help", "-h":
                print("kern-variety [--mode wheel,search,chain|all] [--seeds N]"
                    + " [--runs N] [--run-length N] [--top N] [--no-grids] [--no-recency]")
                return
            default:
                FileHandle.standardError.write(Data("unknown flag \(flag)\n".utf8))
                exit(2)
            }
        }
        try run(options)
    }

    /// Prints the literal boards the determinism test pins. Regenerate with
    /// `swift run --package-path KernCore kern-variety --pin` whenever a
    /// deliberate change to selection moves them, and paste the result in.
    static func pin() throws {
        let dictionary = try WordDictionary()
        for (seed, world) in [(UInt64(5), WorldID.ocean), (99, .library), (12_345, .forest)] {
            let puzzle = WheelPuzzle.generate(seed: seed, world: world, dictionary: dictionary)
            let words = puzzle.placements.map {
                "\($0.word)@\($0.row),\($0.col)\($0.across ? "-" : "|")"
            }
            print("seed \(seed) \(world.rawValue): \(words.joined(separator: " ")) "
                + "| wheel \(String(puzzle.wheelLetters)) | par \(puzzle.parPoints) "
                + "| box \(puzzle.rows)x\(puzzle.cols)")
        }
    }

    // MARK: - Sampling

    static func run(_ options: Options) throws {
        let dictionary = try WordDictionary()
        let worlds = WorldID.allCases
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let firstDay = Date(timeIntervalSince1970: 1_790_000_000)

        print("kern-variety — \(worlds.count) worlds × \(options.seedsPerWorld) seeds,"
            + " \(options.runCount) sittings × \(options.runLength) boards")

        for name in ["wheel", "search", "chain"] where options.modes.contains(name) {
            guard let mode = GameMode(rawValue: name) else { continue }
            let make: (UInt64, WorldID, Set<String>) -> Board = { seed, world, recent in
                board(mode: mode, seed: seed, world: world, dictionary: dictionary, recent: recent)
            }

            var breadth = [Board]()
            for world in worlds {
                for i in 0..<options.seedsPerWorld {
                    breadth.append(make(UInt64(i) &* 0x9E37_79B9_7F4A_7C15 &+ 1, world, []))
                }
            }
            var sittings = [[Board]]()
            for run in 0..<options.runCount {
                let world = worlds[run % worlds.count]
                var sitting = [Board]()
                var window = [Set<String>]()
                for seed in freePlaySeeds(run: run, count: options.runLength) {
                    let next = make(seed, world, window.reduce(into: Set<String>()) {
                        $0.formUnion($1)
                    })
                    sitting.append(next)
                    guard options.recency else { continue }
                    window.append(Set(next.words))
                    if window.count > recentDepth { window.removeFirst() }
                }
                sittings.append(sitting)
            }
            report("\(name.uppercased()) — \(worlds.count) worlds × \(options.seedsPerWorld) seeds",
                   boards: breadth, runs: sittings, options: options)

            var dailies = [Board]()
            for offset in 0..<(options.runLength * 3) {
                let day = utc.date(byAdding: .day, value: offset, to: firstDay)!
                dailies.append(make(DailySeed.seed(mode: mode, day: day, calendar: utc),
                                    WorldID.ofDay(day, calendar: utc), []))
            }
            let dailyRuns = stride(from: 0, to: dailies.count, by: options.runLength).map {
                Array(dailies[$0..<min($0 + options.runLength, dailies.count)])
            }
            report("\(name.uppercased()) — \(dailies.count) consecutive dailies",
                   boards: dailies, runs: dailyRuns, options: options)
        }

        // A few boards printed in full, so variety is something you can look at.
        guard options.showGrids, options.modes.contains("wheel") else { return }
        print("")
        print("== WHEEL — one sitting of \(options.runLength) boards (ocean) ==")
        var window = [Set<String>]()
        for (i, seed) in freePlaySeeds(run: 0, count: options.runLength).enumerated() {
            let puzzle = WheelPuzzle.generate(
                seed: seed, world: .ocean, dictionary: dictionary,
                avoiding: window.reduce(into: Set<String>()) { $0.formUnion($1) })
            let words = puzzle.placements.map(\.word)
            print(pad("\(i + 1).", 4) + words.joined(separator: " "))
            guard options.recency else { continue }
            window.append(Set(words))
            if window.count > recentDepth { window.removeFirst() }
        }
    }

    /// Matches `RecentWords.depth` in the app: how many boards back the
    /// generator steers away from.
    static let recentDepth = 4

    /// Free play seeds the board from the wall clock in milliseconds, so one
    /// sitting is a rising sequence a minute or two apart. Model exactly that.
    static func freePlaySeeds(run: Int, count: Int) -> [UInt64] {
        var rng = SplitMix64(seed: 0x4B45_524E_0000 &+ UInt64(run))
        var clock: UInt64 = 1_790_000_000_000 &+ (rng.next() % 30_000_000)
        var out = [UInt64]()
        for _ in 0..<count {
            out.append(clock)
            clock &+= 60_000 &+ (rng.next() % 150_000)
        }
        return out
    }

    static func board(
        mode: GameMode, seed: UInt64, world: WorldID, dictionary: WordDictionary,
        recent: Set<String> = []
    ) -> Board {
        switch mode {
        case .wheel:
            let puzzle = WheelPuzzle.generate(
                seed: seed, world: world, dictionary: dictionary, avoiding: recent)
            let words = puzzle.placements.map(\.word)
            let base = words.first ?? ""
            let available = puzzle.bonusWords.union(words)
                .filter { $0.count >= 3 && $0 != base && dictionary.isCommon($0) }
            return Board(words: words, available: available, par: puzzle.parPoints,
                         parWords: puzzle.parWords,
                         ranks: words.map { dictionary.commonRank(of: $0) ?? 99_999 },
                         rows: puzzle.rows, cols: puzzle.cols)
        case .search:
            let puzzle = SearchPuzzle.generate(
                seed: seed, world: world, dictionary: dictionary, avoiding: recent)
            let pool = Resonance.load(world).allWords
                .filter { $0.count >= 4 && $0.count <= puzzle.size }
            let words = puzzle.placements.map(\.word)
            return Board(words: words, available: pool, par: puzzle.parPoints,
                         parWords: puzzle.parWords,
                         ranks: words.map { dictionary.commonRank(of: $0) ?? 99_999 })
        case .chain:
            let puzzle = ChainPuzzle.generate(seed: seed, dictionary: dictionary)
            // The par set is what a strong player actually collects.
            let ranked = puzzle.allWords.sorted {
                let a = Scoring.points(forLength: $0.count), b = Scoring.points(forLength: $1.count)
                return a == b ? $0 < $1 : a > b
            }
            let words = Array(ranked.prefix(ChainPuzzle.parWordCount))
            return Board(words: words, available: puzzle.allWords, par: puzzle.parPoints,
                         parWords: puzzle.parWords,
                         ranks: words.map { dictionary.commonRank(of: $0) ?? 99_999 })
        }
    }

    // MARK: - Reporting

    static let bucketOrder = ["3", "4", "5", "6", "7", "8+"]

    static func bucket(_ length: Int) -> String {
        switch length {
        case ...3: "3"
        case 4: "4"
        case 5: "5"
        case 6: "6"
        case 7: "7"
        default: "8+"
        }
    }

    static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
    }

    static func mean(_ xs: [Double]) -> Double { xs.isEmpty ? 0 : xs.reduce(0, +) / Double(xs.count) }

    static func stdev(_ xs: [Double]) -> Double {
        guard xs.count > 1 else { return 0 }
        let m = mean(xs)
        return (xs.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(xs.count - 1)).squareRoot()
    }

    static func report(_ title: String, boards: [Board], runs: [[Board]], options: Options) {
        guard !boards.isEmpty else { return }
        print("")
        print("== \(title) ==")
        print("boards: \(boards.count)")

        var buckets = [String: Int]()
        var perBoard = [String: [Double]]()
        var lengths = [Double]()
        var wordsPerBoard = [Double]()
        for board in boards {
            var local = [String: Int]()
            for word in board.words {
                buckets[bucket(word.count), default: 0] += 1
                local[bucket(word.count), default: 0] += 1
                lengths.append(Double(word.count))
            }
            for name in bucketOrder { perBoard[name, default: []].append(Double(local[name] ?? 0)) }
            wordsPerBoard.append(Double(board.words.count))
        }
        let totalWords = max(buckets.values.reduce(0, +), 1)
        print(String(format: "words/board: mean %.2f", mean(wordsPerBoard)))
        print(String(format: "par points: mean %.2f  sd %.2f", mean(boards.map { Double($0.par) }),
                     stdev(boards.map { Double($0.par) })))
        print(String(format: "par words: mean %.2f  (par time %.0fs — see kern-score)",
                     mean(boards.map { Double($0.parWords) }),
                     Scoring.parTime(
                        forParWords: Int(mean(boards.map { Double($0.parWords) }).rounded()))))
        if boards.contains(where: { $0.rows > 0 }) {
            let widest = boards.map { Double(max($0.rows, $0.cols)) }
            print(String(format: "grid box: mean %.2f  max %.0f  (boards over 9 wide: %d)",
                         mean(widest), widest.max() ?? 0,
                         boards.filter { max($0.rows, $0.cols) > 9 }.count))
        }
        print(String(format: "word length: mean %.2f  sd %.2f", mean(lengths), stdev(lengths)))
        print("length mix (share of all words | mean per board):")
        for name in bucketOrder {
            let n = buckets[name] ?? 0
            print("  " + pad(name, 4) + String(
                format: "%6d  %5.1f%%   %.2f/board",
                n, Double(n) * 100 / Double(totalWords), mean(perBoard[name] ?? [])))
        }
        let threeHeavy = boards.filter { board in
            !board.words.isEmpty
                && Double(board.words.filter { $0.count <= 3 }.count) / Double(board.words.count) >= 0.5
        }.count
        print(String(format: "boards >=50%% three-letter words: %d (%.1f%%)",
                     threeHeavy, Double(threeHeavy) * 100 / Double(boards.count)))
        let noLong = boards.filter { !$0.words.contains { $0.count >= 5 } }.count
        print(String(format: "boards with no word 5+ letters: %d (%.1f%%)",
                     noLong, Double(noLong) * 100 / Double(boards.count)))
        let anchored = boards.filter { $0.words.dropFirst().contains { $0.count >= 5 } }.count
        print(String(format: "boards with a 5+ word besides the anchor: %d (%.1f%%)",
                     anchored, Double(anchored) * 100 / Double(boards.count)))
        let thinRamp = boards.filter { $0.words.filter { $0.count <= 4 }.count < 2 }.count
        print(String(format: "boards with fewer than 2 on-ramp words (<=4): %d (%.1f%%)",
                     thinRamp, Double(thinRamp) * 100 / Double(boards.count)))
        let ranks = boards.flatMap(\.ranks).sorted()
        if !ranks.isEmpty {
            let deep = ranks.filter { $0 >= 8_000 }.count
            print(String(format: "word familiarity: median rank %d  mean %.0f  deeper than 8000: %.1f%%",
                         ranks[ranks.count / 2], mean(ranks.map(Double.init)),
                         Double(deep) * 100 / Double(ranks.count)))
            var byLength = [String: [Int]]()
            for board in boards {
                for (word, rank) in zip(board.words, board.ranks) {
                    byLength[bucket(word.count), default: []].append(rank)
                }
            }
            print("  median rank by length:")
            for name in bucketOrder {
                guard let list = byLength[name]?.sorted(), !list.isEmpty else { continue }
                print("    " + pad(name, 4) + String(
                    format: "median %6d   deeper than 8000: %5.1f%%", list[list.count / 2],
                    Double(list.filter { $0 >= 8_000 }.count) * 100 / Double(list.count)))
            }
        }

        var used = Set<String>()
        var availableUnion = Set<String>()
        var frequency = [String: Int]()
        for board in boards {
            used.formUnion(board.words)
            availableUnion.formUnion(board.available)
            for word in Set(board.words) { frequency[word, default: 0] += 1 }
        }
        let coverage = availableUnion.isEmpty ? 0 : Double(used.count) * 100 / Double(availableUnion.count)
        print("distinct words shown: \(used.count) of \(availableUnion.count) available"
            + String(format: " (%.1f%%)", coverage))

        print("most frequent words (share of boards containing it):")
        for (word, count) in frequency.sorted(by: { ($1.value, $0.key) < ($0.value, $1.key) })
            .prefix(options.top) {
            print("  " + pad(word, 11)
                + String(format: "%5d  %5.1f%%", count, Double(count) * 100 / Double(boards.count)))
        }

        guard !runs.isEmpty else { return }
        var repeatPerBoard = [Double]()
        var adjacentRepeats = [Double]()
        var distinctShare = [Double]()
        var halfReruns = 0
        var counted = 0
        for run in runs {
            var seen = Set<String>()
            var previous = Set<String>()
            var slots = 0
            for board in run {
                adjacentRepeats.append(Double(board.words.filter { previous.contains($0) }.count))
                previous = Set(board.words)
                let repeats = board.words.filter { seen.contains($0) }.count
                repeatPerBoard.append(Double(repeats))
                counted += 1
                if !board.words.isEmpty, Double(repeats) / Double(board.words.count) >= 0.5 {
                    halfReruns += 1
                }
                seen.formUnion(board.words)
                slots += board.words.count
            }
            if slots > 0 { distinctShare.append(Double(seen.count) * 100 / Double(slots)) }
        }
        print("sitting of \(options.runLength) consecutive boards (\(runs.count) sittings):")
        print(String(format: "  words already seen earlier in the sitting: mean %.2f/board",
                     mean(repeatPerBoard)))
        print(String(format: "  words repeated from the board just before:  mean %.2f/board",
                     mean(adjacentRepeats)))
        print(String(format: "  boards that are >=50%% re-runs: %d (%.1f%%)",
                     halfReruns, Double(halfReruns) * 100 / Double(max(counted, 1))))
        print(String(format: "  distinct words as a share of word slots: %.1f%%", mean(distinctShare)))
        var worst = [Double]()
        for run in runs {
            var tally = [String: Int]()
            for board in run { for word in Set(board.words) { tally[word, default: 0] += 1 } }
            worst.append(Double(tally.values.max() ?? 0))
        }
        print(String(format: "  most boards one word appeared on: max %.0f  mean %.2f",
                     worst.max() ?? 0, mean(worst)))
    }
}
