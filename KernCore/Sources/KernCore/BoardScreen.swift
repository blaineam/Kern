import Foundation

/// Boards must never *display* profanity, even by accident: random fill (or
/// unlucky dice) can spell something vile along a row, column, or diagonal
/// without any player action. Generators run every straight line, forward and
/// backward, past this screen and re-roll deterministically on a hit.
///
/// The list covers English plus the Latin-script cores of the Big 8 store
/// languages (German, Spanish, French, Italian, Portuguese) and common
/// romanizations (Japanese, Korean, Chinese) — acceptance is already gated by
/// the English dictionary, so this guards what a screenshot could show.
/// Entries are substrings; collisions with innocent words (say "grape"
/// containing "rape") only cost an invisible re-roll, so the list leans safe.
/// Deliberately absent: fragments so common they'd churn generation for no
/// display win ("hell" in shell, "butt" in butterfly, "coon" in raccoon).
public enum BoardScreen {
    public static let flagged: [String] = [
        // English
        "fuck", "shit", "cunt", "jizz", "nigg", "piss", "crap", "damn",
        "dick", "tits", "slut", "whore", "wank", "twat", "porn", "rape",
        "arse", "fart", "turd", "poop", "anus", "boob", "ass", "sex",
        "spic", "kike", "dyke", "gook", "chink", "wetback", "nazi", "kkk",
        // German
        "fick", "arsch", "fotze", "scheiss", "hure", "wichs", "muschi",
        "titten",
        // Spanish
        "puta", "puto", "mierda", "joder", "polla", "verga", "culo",
        "pendejo", "carajo", "chinga", "cabron",
        // French
        "merde", "putain", "salope", "connard", "connasse", "encule",
        "pute", "foutre", "salaud",
        // Italian
        "cazzo", "figa", "stronzo", "puttana", "troia", "minchia",
        // Portuguese
        "caralho", "foda", "foder", "buceta", "porra", "bosta",
        // Romanized Japanese / Korean / Chinese
        "kuso", "manko", "shibal", "ssibal", "sibal", "tamade", "caonima",
        "shabi",
    ]

    /// Every straight line of a row-major square grid: rows, columns, and all
    /// diagonals (both slopes) of length >= 3, as display strings.
    /// `spell` maps a tile to what it renders (Chain's q tile shows "qu").
    public static func lines(
        size: Int, letters: [Character], spell: (Character) -> String = { String($0) }
    ) -> [String] {
        var out = [String]()
        func line(_ cells: [Int]) {
            guard cells.count >= 3 else { return }
            out.append(cells.map { spell(letters[$0]) }.joined())
        }
        for r in 0..<size { line((0..<size).map { r * size + $0 }) }
        for c in 0..<size { line((0..<size).map { $0 * size + c }) }
        for start in 0..<(2 * size - 1) {
            var downRight = [Int]()
            var downLeft = [Int]()
            for r in 0..<size {
                let cRight = start - (size - 1) + r
                if (0..<size).contains(cRight) { downRight.append(r * size + cRight) }
                let cLeft = start - r
                if (0..<size).contains(cLeft) { downLeft.append(r * size + cLeft) }
            }
            line(downRight)
            line(downLeft)
        }
        return out
    }

    /// The first flagged string readable on the grid, or nil when clean.
    public static func firstViolation(
        size: Int, letters: [Character], spell: (Character) -> String = { String($0) }
    ) -> String? {
        for text in lines(size: size, letters: letters, spell: spell) {
            let reversed = String(text.reversed())
            for term in flagged where text.contains(term) || reversed.contains(term) {
                return term
            }
        }
        return nil
    }

    /// Salt for deterministic re-rolls: attempt 0 is the plain seed, so clean
    /// first tries are byte-identical to unscreened generation.
    public static func salted(_ seed: UInt64, attempt: Int) -> UInt64 {
        attempt == 0 ? seed : seed ^ (UInt64(attempt) &* 0x9E37_79B9_7F4A_7C15)
    }
}
