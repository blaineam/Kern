import Foundation

/// Search mode: words hidden in a letter grid along straight lines in any of
/// 8 directions. The word pool is the world's resonance list — an Ocean board
/// hides ocean words — which keeps every hidden word familiar AND makes the
/// world light up constantly as you find them. Daily boards fix the world
/// (world-of-the-day) so everyone searches the same grid.
public struct SearchPuzzle: Sendable {
    public struct Placement: Sendable, Equatable {
        public let word: String
        public let row: Int
        public let col: Int
        /// One of 8 unit steps; (dr, dc) each in -1...1, never both zero.
        public let dr: Int
        public let dc: Int
    }

    public let size: Int
    /// Row-major grid letters after decoy fill.
    public let letters: [Character]
    public let placements: [Placement]
    public let parPoints: Int
    /// The work par asks for: the board is done when all eight hidden words
    /// are found, so a placement is a find.
    public var parWords: Int { placements.count }

    /// `recent` is the handful of words the player just saw. A world's
    /// vocabulary is small — eight of roughly fifty per board — so without
    /// this a sitting cycles the same words every second or third grid. It
    /// only reorders (a recent word still places when nothing else fits) and
    /// defaults to empty, so dailies stay byte-identical for everyone.
    public static func generate(
        seed: UInt64,
        world: WorldID,
        dictionary: WordDictionary,
        size: Int = 8,
        wordTarget: Int = 8,
        avoiding recent: Set<String> = []
    ) -> SearchPuzzle {
        // Decoy fill is random letters: it can accidentally spell something
        // unprintable along a line. Screen the finished grid and re-roll the
        // whole board deterministically until clean.
        var puzzle = attempt(seed: seed, world: world, dictionary: dictionary,
                             size: size, wordTarget: wordTarget, recent: recent)
        var tries = 1
        while tries < 64,
              BoardScreen.firstViolation(size: size, letters: puzzle.letters) != nil {
            puzzle = attempt(
                seed: BoardScreen.salted(seed, attempt: tries),
                world: world, dictionary: dictionary, size: size,
                wordTarget: wordTarget, recent: recent)
            tries += 1
        }
        return puzzle
    }

    private static func attempt(
        seed: UInt64,
        world: WorldID,
        dictionary: WordDictionary,
        size: Int,
        wordTarget: Int,
        recent: Set<String>
    ) -> SearchPuzzle {
        var rng = SplitMix64(seed: seed)
        let resonance = Resonance.load(world)
        // Familiar, grid-sized words only.
        let shuffled = resonance.allWords
            .filter { $0.count >= 4 && $0.count <= size }
            .sorted()
            .shuffled(using: &rng)
        // A stable partition, so an empty `recent` leaves the order untouched.
        let pool = recent.isEmpty
            ? shuffled
            : shuffled.filter { !recent.contains($0) } + shuffled.filter { recent.contains($0) }

        var cells = [Character?](repeating: nil, count: size * size)
        var placements = [Placement]()
        let steps = [(0, 1), (1, 0), (1, 1), (1, -1), (0, -1), (-1, 0), (-1, -1), (-1, 1)]

        func tryPlace(_ word: String) -> Bool {
            var spots = [(Int, Int, Int, Int)]()
            for row in 0..<size {
                for col in 0..<size {
                    for (dr, dc) in steps {
                        let endR = row + dr * (word.count - 1)
                        let endC = col + dc * (word.count - 1)
                        if endR >= 0, endR < size, endC >= 0, endC < size {
                            spots.append((row, col, dr, dc))
                        }
                    }
                }
            }
            spots.shuffle(using: &rng)
            for (row, col, dr, dc) in spots {
                var ok = true
                for (i, ch) in word.enumerated() {
                    let cell = cells[(row + dr * i) * size + (col + dc * i)]
                    if let cell, cell != ch { ok = false; break }
                }
                guard ok else { continue }
                for (i, ch) in word.enumerated() {
                    cells[(row + dr * i) * size + (col + dc * i)] = ch
                }
                placements.append(Placement(word: word, row: row, col: col, dr: dr, dc: dc))
                return true
            }
            return false
        }

        for word in pool where placements.count < wordTarget {
            // Words already hidden inside longer placed words would double-find.
            guard !placements.contains(where: { $0.word.contains(word) || word.contains($0.word) }) else { continue }
            _ = tryPlace(word)
        }

        // Decoy fill drawn from the placed words' own letter histogram, so the
        // noise looks like the signal.
        var histogram = [Character]()
        for p in placements { histogram.append(contentsOf: p.word) }
        if histogram.isEmpty { histogram = Array("etaoinshrdlu") }
        let letters = cells.map { $0 ?? histogram[Int(rng.next() % UInt64(histogram.count))] }

        let par = placements.reduce(0) { $0 + Scoring.points(forLength: $1.word.count) }
        return SearchPuzzle(size: size, letters: letters, placements: placements, parPoints: par)
    }
}
