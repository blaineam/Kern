import Foundation
import KernCore

/// Score report: measures what the shared formula actually PAYS OUT, per mode,
/// across a large sample of boards and a spread of player paces.
///
///     swift run --package-path KernCore kern-score
///     swift run --package-path KernCore kern-score --seeds 40 --paces 6,10,16
///
/// The variety report asks what a board looks like. This one asks what it is
/// worth: how many words a competent player must find to reach par, how many
/// seconds per word the par clock grants for that work, and where the finished
/// scores actually land. A mode whose scores pile up on one number is not
/// scoring; it is stamping.
@main
struct ScoreReport {
    struct Options {
        var seedsPerWorld = 24
        var modes: Set<String> = ["wheel", "search", "chain"]
        /// Seconds a player spends per word found. Swept, not guessed: the
        /// honest headline is the pace at which a bonus becomes reachable.
        var paces: [Double] = [5, 8, 12, 18]
    }

    /// One simulated run reduced to the numbers the formula consumes.
    struct Run {
        let mode: GameMode
        let parPoints: Int
        let parTime: TimeInterval
        /// Words the mode requires before it completes, in the order a player
        /// plausibly finds them.
        let wordsToPar: Int
        /// The theoretical floor: the fewest words that can add up to par.
        let richestWordsToPar: Int
        /// What the board itself claims par's work is — what sets the clock.
        let declaredParWords: Int
        /// parTime / wordsToPar — model-free, and the whole story.
        var budgetPerWord: Double { wordsToPar > 0 ? parTime / Double(wordsToPar) : .infinity }

        func score(pace: Double) -> Int {
            Scoring.score(earnedPoints: parPoints, parPoints: parPoints,
                          parWords: declaredParWords,
                          elapsed: Double(wordsToPar) * pace)
        }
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
            case "--paces":
                options.paces = value().split(separator: ",").compactMap { Double($0) }
            case "--mode":
                let v = value()
                options.modes = v == "all"
                    ? ["wheel", "search", "chain"]
                    : Set(v.split(separator: ",").map(String.init))
            case "--help", "-h":
                print("kern-score [--mode wheel,search,chain|all] [--seeds N] [--paces a,b,c]")
                return
            default:
                FileHandle.standardError.write(Data("unknown flag \(flag)\n".utf8))
                exit(2)
            }
        }
        try run(options)
    }

    static func run(_ options: Options) throws {
        let dictionary = try WordDictionary()
        let worlds = WorldID.allCases
        print("kern-score — \(worlds.count) worlds × \(options.seedsPerWorld) seeds"
            + "  (ceiling \(Scoring.qualityMax + Scoring.speedBonusMax))")

        for name in ["wheel", "search", "chain"] where options.modes.contains(name) {
            guard let mode = GameMode(rawValue: name) else { continue }
            var runs = [Run]()
            for world in worlds {
                for i in 0..<options.seedsPerWorld {
                    let seed = UInt64(i) &* 0x9E37_79B9_7F4A_7C15 &+ 1
                    runs.append(simulate(mode: mode, seed: seed, world: world,
                                         dictionary: dictionary))
                }
            }
            report(name.uppercased(), runs: runs, options: options)
        }
    }

    // MARK: - Simulation

    /// A competent player: finds the words a player can actually see first —
    /// the everyday ones, shortest before longest — and stops the moment the
    /// mode says the board is done. Chain's par is a point total, so the run
    /// ends when those points are banked; Wheel and Search end when every
    /// placement is filled.
    static func simulate(
        mode: GameMode, seed: UInt64, world: WorldID, dictionary: WordDictionary
    ) -> Run {
        let board = Daily.freeBoard(mode: mode, world: world, seed: seed, dictionary: dictionary)
        let par = board.parPoints
        let parTime = Scoring.parTime(forParWords: board.parWords)

        switch mode {
        case .wheel, .search:
            let count = board.parWords
            return Run(mode: mode, parPoints: par, parTime: parTime,
                       wordsToPar: count, richestWordsToPar: count,
                       declaredParWords: board.parWords)
        case .chain:
            guard let chain = board.chain else {
                return Run(mode: mode, parPoints: par, parTime: 0, wordsToPar: 0,
                           richestWordsToPar: 0, declaredParWords: 0)
            }
            return Run(mode: mode, parPoints: par, parTime: parTime,
                       wordsToPar: wordsToReach(
                           par, in: findableOrder(chain.allWords, dictionary: dictionary)),
                       richestWordsToPar: wordsToReach(par, in: chain.allWords.sorted {
                           let a = Scoring.points(forLength: $0.count)
                           let b = Scoring.points(forLength: $1.count)
                           return a == b ? $0 < $1 : a > b
                       }),
                       declaredParWords: board.parWords)
        }
    }

    /// The order a player finds them in: words they know, shortest first, then
    /// by everyday frequency. The same ordering the hint system uses to decide
    /// what a player will recognize.
    static func findableOrder(_ words: Set<String>, dictionary: WordDictionary) -> [String] {
        words.sorted {
            let a = (dictionary.isCommon($0) ? 0 : 1, $0.count,
                     dictionary.commonRank(of: $0) ?? .max, $0)
            let b = (dictionary.isCommon($1) ? 0 : 1, $1.count,
                     dictionary.commonRank(of: $1) ?? .max, $1)
            return a < b
        }
    }

    static func wordsToReach(_ par: Int, in order: [String]) -> Int {
        var points = 0
        for (index, word) in order.enumerated() {
            points += Scoring.points(forLength: word.count)
            if points >= par { return index + 1 }
        }
        return order.count
    }

    // MARK: - Reporting

    static func mean(_ xs: [Double]) -> Double { xs.isEmpty ? 0 : xs.reduce(0, +) / Double(xs.count) }

    static func percentile(_ xs: [Double], _ p: Double) -> Double {
        guard !xs.isEmpty else { return 0 }
        let sorted = xs.sorted()
        return sorted[min(sorted.count - 1, max(0, Int((p * Double(sorted.count)).rounded(.down))))]
    }

    static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
    }

    static func report(_ title: String, runs: [Run], options: Options) {
        guard !runs.isEmpty else { return }
        print("")
        print("== \(title) — \(runs.count) boards ==")
        print(String(format: "par points:  mean %.1f   par time: mean %.0fs",
                     mean(runs.map { Double($0.parPoints) }),
                     mean(runs.map(\.parTime))))
        print(String(format: "words to par (as a player finds them): mean %.1f  p10 %.0f  p90 %.0f"
                     + "  min %.0f  max %.0f",
                     mean(runs.map { Double($0.wordsToPar) }),
                     percentile(runs.map { Double($0.wordsToPar) }, 0.10),
                     percentile(runs.map { Double($0.wordsToPar) }, 0.90),
                     runs.map { Double($0.wordsToPar) }.min() ?? 0,
                     runs.map { Double($0.wordsToPar) }.max() ?? 0))
        print(String(format: "words the board DECLARES par to be (sets the clock): mean %.1f",
                     mean(runs.map { Double($0.declaredParWords) })))
        print(String(format: "words to par (richest words first):    mean %.1f",
                     mean(runs.map { Double($0.richestWordsToPar) })))
        let budgets = runs.map(\.budgetPerWord)
        print(String(format: "SECONDS PER WORD the par clock grants: mean %.1f  p10 %.1f  p90 %.1f",
                     mean(budgets), percentile(budgets, 0.10), percentile(budgets, 0.90)))

        print("score at par, by player pace (seconds per word found):")
        print("  " + pad("pace", 8) + pad("mean", 9) + pad("min", 8) + pad("max", 8)
            + pad("=10000", 9) + "speed>0")
        for pace in options.paces {
            let scores = runs.map { Double($0.score(pace: pace)) }
            let stamped = scores.filter { $0 == 10_000 }.count
            let bonused = scores.filter { $0 > 10_000 }.count
            print("  " + pad(String(format: "%.0fs", pace), 8)
                + pad(String(format: "%.0f", mean(scores)), 9)
                + pad(String(format: "%.0f", scores.min() ?? 0), 8)
                + pad(String(format: "%.0f", scores.max() ?? 0), 8)
                + pad(String(format: "%.0f%%", Double(stamped) * 100 / Double(scores.count)), 9)
                + String(format: "%.0f%%", Double(bonused) * 100 / Double(scores.count)))
        }
        let fastest = options.paces.min() ?? 0
        let reachable = runs.filter { $0.budgetPerWord > fastest }.count
        print(String(format: "boards where a %.0fs/word player earns ANY speed bonus: %d (%.1f%%)",
                     fastest, reachable, Double(reachable) * 100 / Double(runs.count)))
    }
}
