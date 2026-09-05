import Foundation

/// The fairness contract: one formula, identical caps, across every mode, world,
/// and level. Nothing cosmetic may ever enter this file.
public enum Scoring {
    /// 10,000 + 1,000: a perfect, instant run scores 11,000. The ×10 scale
    /// (over the original 1,100 ceiling) exists for feel and finer speed
    /// resolution — the fairness properties are identical.
    public static let qualityMax = 10_000
    public static let speedBonusMax = 1_000

    /// Point value of a single word, shared by all modes (Boggle-lineage curve).
    public static func points(forLength length: Int) -> Int {
        switch length {
        case ..<3: return 0
        case 3, 4: return 1
        case 5: return 2
        case 6: return 3
        case 7: return 5
        default: return 11
        }
    }

    /// A fixed warm-up: reading a cold board costs the same everywhere.
    public static let warmUpSeconds: TimeInterval = 30
    /// The allowance a board grants for each word its par asks for.
    public static let secondsPerParWord: TimeInterval = 18

    /// Par time is measured in the work par asks for — WORDS, not points.
    ///
    /// This used to be `60 + 4 × par points`, and that quietly broke the
    /// promise three lines above. A point is not a unit of player time; a word
    /// is. Wheel's par is seven crossword slots worth 11.7 points, so the old
    /// curve granted 15.3 seconds per word. Chain's par is 49 points, which a
    /// player banks by finding about forty-three short words — the same curve
    /// granted 6.7 seconds each, for four solid minutes, on a board that shows
    /// no word list at all. Chain's speed bonus was therefore unreachable, and
    /// every competent Chain run scored exactly 10,000: 96% of them at a brisk
    /// eight seconds a word, measured over 432 boards by `kern-score`.
    ///
    /// So the unit changed and the contract did not. There is still one curve
    /// with one pair of constants for every mode, world and level; it is now
    /// stated in the only quantity that means the same thing in all three
    /// modes. Equal seconds per word of par is what "speed pressure is
    /// comparable across boards and modes" was always trying to say.
    ///
    /// Dropping points from the clock also drops a false correction. Length
    /// scales difficulty when you must *think of* a word — but Search prints
    /// its eight hidden words above the grid, and a long word in a word search
    /// is the easy one: a longer, more distinctive line to spot. Paying Search
    /// extra time for long words was rewarding the easier board.
    public static func parTime(forParWords words: Int) -> TimeInterval {
        warmUpSeconds + Double(max(0, words)) * secondsPerParWord
    }

    /// `parWords` is how many words par actually asks for — Wheel and Search
    /// count their placements; Chain counts the words a player must find to
    /// bank par's points, which is not the same as the number of words par is
    /// nominally built from. See `ChainPuzzle.parWords`.
    public static func score(
        earnedPoints: Int, parPoints: Int, parWords: Int, elapsed: TimeInterval
    ) -> Int {
        guard parPoints > 0 else { return 0 }
        let quality = min(1, max(0, Double(earnedPoints) / Double(parPoints)))
        let parTime = parTime(forParWords: parWords)
        let speed = min(1, max(0, (parTime - elapsed) / parTime))
        return Int((Double(qualityMax) * quality).rounded())
            + Int((Double(speedBonusMax) * speed * quality).rounded())
    }
}
