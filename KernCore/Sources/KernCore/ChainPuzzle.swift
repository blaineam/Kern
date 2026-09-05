import Foundation

/// Chain mode: a seeded letter grid where any path through adjacent tiles
/// (8 directions, each tile once per word) spells a candidate word.
public struct ChainPuzzle: Sendable {
    public let size: Int
    /// Row-major tile letters. 'q' renders and plays as "qu" (Boggle lineage).
    public let letters: [Character]
    /// Every findable word, solver-enumerated at generation.
    public let allWords: Set<String>
    public let parPoints: Int

    /// How many words a player must actually find to bank par.
    ///
    /// Not `parWordCount`. Par is the board's twenty-five STRONGEST words, and
    /// a player collects the ones they can see: the short everyday ones worth
    /// a point each. Reaching a 49-point par therefore takes about forty-three
    /// finds, not twenty-five, and the clock is spent per find. Wheel and
    /// Search can just count their placements; Chain has to work it out, and
    /// nothing else may set its par time.
    public let parWords: Int

    /// Par is the top-N findable words, not the whole enumeration: a strong 4×4
    /// hides 200+ words and nobody finds them all — quality must be able to
    /// reach 1.0 or the speed bonus (speed × quality) never pays out either.
    public static let parWordCount = 25

    // Classic 16-die distribution (public domain letter frequencies).
    static let dice: [String] = [
        "aaeegn", "abbjoo", "achops", "affkps",
        "aoottw", "cimotu", "deilrx", "delrvy",
        "distty", "eeghnw", "eeinsu", "ehrtvw",
        "eiosst", "elrtty", "himnqu", "hlnnrz",
    ]

    public static func generate(seed: UInt64, dictionary: WordDictionary) -> ChainPuzzle {
        // Re-roll (deterministically) any board whose rows, columns, or
        // diagonals happen to spell something the game must never display.
        var letters = [Character]()
        for attempt in 0..<64 {
            var rng = SplitMix64(seed: BoardScreen.salted(seed, attempt: attempt))
            let order = dice.shuffled(using: &rng)
            letters = order.map { die -> Character in
                die[die.index(die.startIndex, offsetBy: Int(rng.next() % 6))]
            }
            if BoardScreen.firstViolation(size: 4, letters: letters, spell: Self.spelled) == nil {
                break
            }
        }
        return ChainPuzzle(size: 4, letters: letters, dictionary: dictionary)
    }

    /// Build from explicit letters (tests, tutorial's scripted boards).
    public init(size: Int, letters: [Character], dictionary: WordDictionary) {
        precondition(letters.count == size * size)
        self.size = size
        self.letters = letters
        self.allWords = Self.solve(size: size, letters: letters, dictionary: dictionary)
        let points = allWords.map { Scoring.points(forLength: $0.count) }.sorted(by: >)
        let par = points.prefix(Self.parWordCount).reduce(0, +)
        self.parPoints = par
        self.parWords = Self.findsToReach(par, in: allWords, dictionary: dictionary)
    }

    /// Walk the board the way a player does — words they already know first,
    /// shortest before longest, then by everyday frequency — and count the
    /// finds it takes to bank `par` points. The same ordering the hint system
    /// uses to decide what a player will recognize, so the clock is set by the
    /// game's own model of what is findable rather than by a second opinion.
    /// Total ordering (the word itself breaks the last tie), so a seed's par
    /// time is as deterministic as its letters.
    static func findsToReach(
        _ par: Int, in words: Set<String>, dictionary: WordDictionary
    ) -> Int {
        let order = words.sorted {
            (dictionary.isCommon($0) ? 0 : 1, $0.count,
             dictionary.commonRank(of: $0) ?? .max, $0)
                < (dictionary.isCommon($1) ? 0 : 1, $1.count,
                   dictionary.commonRank(of: $1) ?? .max, $1)
        }
        var banked = 0
        for (index, word) in order.enumerated() {
            banked += Scoring.points(forLength: word.count)
            if banked >= par { return index + 1 }
        }
        return order.count
    }

    /// The letters a tile contributes. One tile, one letter — including Q.
    ///
    /// Boggle's Q die famously reads "Qu" because Q is nearly always followed
    /// by U, and Kern shipped that convention. It is wrong here: a tile that
    /// silently spends two of a word's letters is a puzzle about the game's
    /// rules rather than about the word, and players read it as a bug. A Q on
    /// this board is a Q; QU words need the U that the same die also rolls.
    public static func spelled(_ tile: Character) -> String { String(tile) }

    /// How the tile is printed on the board — a plain capital, every letter.
    public static func printed(_ tile: Character) -> String { String(tile).uppercased() }

    /// Is `word` findable on this board (path exists) AND in the dictionary?
    /// The UI validates paths itself during a drag; this is the engine truth.
    public func isFindable(_ word: String) -> Bool { allWords.contains(word) }

    /// The full tile path spelling `word` — the hint system animates it in
    /// order. Deterministic (lowest start, first found) and nil for words not
    /// on this board.
    public func path(for word: String) -> [Int]? {
        guard allWords.contains(word) else { return nil }
        let target = Array(word.unicodeScalars.map { Character(UnicodeScalar($0)) })
        var trail: [Int] = []

        func matches(_ index: Int, _ position: Int, _ visited: UInt64) -> Bool {
            let spelled = Array(Self.spelled(letters[index]))
            guard position + spelled.count <= target.count,
                  Array(target[position..<(position + spelled.count)]) == spelled
            else { return false }
            trail.append(index)
            let next = position + spelled.count
            if next == target.count { return true }
            let row = index / size, col = index % size
            for dr in -1...1 {
                for dc in -1...1 where !(dr == 0 && dc == 0) {
                    let r = row + dr, c = col + dc
                    guard r >= 0, r < size, c >= 0, c < size else { continue }
                    let n = r * size + c
                    if visited & (1 << UInt64(n)) == 0,
                       matches(n, next, visited | (1 << UInt64(n))) {
                        return true
                    }
                }
            }
            trail.removeLast()
            return false
        }

        for start in 0..<(size * size) {
            trail.removeAll(keepingCapacity: true)
            if matches(start, 0, 1 << UInt64(start)) { return trail }
        }
        return nil
    }

    /// Back-compat convenience: where the hinted word begins.
    public func startTile(for word: String) -> Int? { path(for: word)?.first }

    private static func solve(size: Int, letters: [Character], dictionary: WordDictionary) -> Set<String> {
        var found = Set<String>()
        var spelledStack = ""

        func neighbors(_ index: Int) -> [Int] {
            let row = index / size, col = index % size
            var out = [Int]()
            for dr in -1...1 {
                for dc in -1...1 where !(dr == 0 && dc == 0) {
                    let r = row + dr, c = col + dc
                    if r >= 0, r < size, c >= 0, c < size { out.append(r * size + c) }
                }
            }
            return out
        }

        func advanceThroughTile(_ cursor: WordDictionary.Cursor, _ tile: Character) -> WordDictionary.Cursor? {
            var current = cursor
            for scalar in spelled(tile).unicodeScalars {
                guard let next = dictionary.advance(current, letter: UInt8(scalar.value - 97)) else { return nil }
                current = next
            }
            return current
        }

        func walk(_ index: Int, _ cursor: WordDictionary.Cursor, _ visited: UInt64) {
            guard let next = advanceThroughTile(cursor, letters[index]) else { return }
            spelledStack += Self.spelled(letters[index])
            if next.isWord, spelledStack.count >= 3 { found.insert(spelledStack) }
            for n in neighbors(index) where visited & (1 << UInt64(n)) == 0 {
                walk(n, next, visited | (1 << UInt64(n)))
            }
            spelledStack.removeLast(Self.spelled(letters[index]).count)
        }

        for start in 0..<(size * size) {
            walk(start, dictionary.rootCursor, 1 << UInt64(start))
        }
        return found
    }
}
