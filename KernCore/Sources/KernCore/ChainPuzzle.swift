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
        var rng = SplitMix64(seed: seed)
        let order = dice.shuffled(using: &rng)
        let letters = order.map { die -> Character in
            die[die.index(die.startIndex, offsetBy: Int(rng.next() % 6))]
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
        self.parPoints = points.prefix(Self.parWordCount).reduce(0, +)
    }

    /// The letters a tile contributes ("qu" for 'q').
    public static func spelled(_ tile: Character) -> String {
        tile == "q" ? "qu" : String(tile)
    }

    /// Is `word` findable on this board (path exists) AND in the dictionary?
    /// The UI validates paths itself during a drag; this is the engine truth.
    public func isFindable(_ word: String) -> Bool { allWords.contains(word) }

    /// A tile index from which `word` can be traced — the hint system wiggles
    /// it. Deterministic (lowest index) and nil for words not on this board.
    public func startTile(for word: String) -> Int? {
        guard allWords.contains(word) else { return nil }
        let target = Array(word.unicodeScalars.map { Character(UnicodeScalar($0)) })

        func matches(_ index: Int, _ position: Int, _ visited: UInt64) -> Bool {
            let spelled = Array(Self.spelled(letters[index]))
            guard position + spelled.count <= target.count,
                  Array(target[position..<(position + spelled.count)]) == spelled
            else { return false }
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
            return false
        }

        for start in 0..<(size * size) where matches(start, 0, 1 << UInt64(start)) {
            return start
        }
        return nil
    }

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
