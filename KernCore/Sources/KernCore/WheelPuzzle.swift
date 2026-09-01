import Foundation

/// Wheel mode: a letter wheel below, a mini crossword above. Swiping chains
/// through wheel letters spells words; grid words fill the crossword, other
/// valid words bank as bonus. Par is the placed grid — bonus words compensate
/// for missed grid words (Scoring clamps quality at 1), so skill still shows
/// without breaking the shared ceiling.
public struct WheelPuzzle: Sendable {
    public struct Placement: Sendable, Equatable {
        public let word: String
        public let row: Int
        public let col: Int
        public let across: Bool
    }

    /// A pre-revealed grid cell: the crossword never starts cold.
    public struct Starter: Sendable, Equatable, Hashable {
        public let row: Int
        public let col: Int
        public let letter: Character

        public init(row: Int, col: Int, letter: Character) {
            self.row = row
            self.col = col
            self.letter = letter
        }
    }

    public let wheelLetters: [Character]
    public let placements: [Placement]
    public let bonusWords: Set<String>
    public let parPoints: Int
    public let rows: Int
    public let cols: Int
    /// Seeded, so every player's daily shows the same starter letters.
    public let starters: [Starter]

    public static func generate(
        seed: UInt64, world: WorldID? = nil, dictionary: WordDictionary
    ) -> WheelPuzzle {
        var rng = SplitMix64(seed: seed)

        // The world's own vocabulary anchors the crossword when it can: an
        // Ocean wheel builds from an ocean word. Themed bases try first;
        // the generic reservoir backs them up.
        var themed = Set<String>()
        var themedBases = [String]()
        if let world {
            themed = Resonance.load(world).allWords
            themedBases = themed
                .filter {
                    $0.count >= 6 && $0.count <= 7 && Set($0).count >= 5
                        && dictionary.contains($0) && dictionary.isCommon($0)
                }
                .sorted()
                .shuffled(using: &rng)
        }

        // Reservoir-sample generic candidates in one dictionary pass:
        // 6–7 letters, at least 5 distinct (richer sub-word pools), and
        // COMMON — the game never requires arcana (no EDH crosswords).
        let candidateCount = 12
        var reservoir = [String]()
        var seen = 0
        dictionary.enumerateWords(minLength: 6, maxLength: 7) { word in
            guard Set(word).count >= 5, dictionary.isCommon(word) else { return }
            seen += 1
            if reservoir.count < candidateCount {
                reservoir.append(word)
            } else {
                let j = Int(rng.next() % UInt64(seen))
                if j < candidateCount { reservoir[j] = word }
            }
        }
        reservoir.shuffle(using: &rng)

        // Themed bases anchor about half of all boards. Always-themed-first
        // made small seasonal lists repeat the same few anchors board after
        // board (Summer has ~10 eligible bases); on reservoir-led boards the
        // world's words still light up wherever they fit as sub-words.
        let themedLeads = !themedBases.isEmpty && rng.next().isMultiple(of: 2)
        for base in themedLeads ? themedBases + reservoir : reservoir + themedBases {
            let letters = Array(base).shuffled(using: &rng)
            let buildable = dictionary.words(fromLetters: letters)
            guard buildable.count >= 12 else { continue }
            if let puzzle = layout(
                base: base, wheel: letters, buildable: buildable,
                themed: themed, dictionary: dictionary, rng: &rng
            ) {
                return puzzle
            }
        }
        // The reservoir is never empty for a 22k-word common pool; the
        // fallback simply relaxes the sub-word richness requirement.
        let base = reservoir[0]
        let letters = Array(base).shuffled(using: &rng)
        let buildable = dictionary.words(fromLetters: letters)
        // minimumPlaced 1 always succeeds: the base word alone is a valid
        // (degenerate) grid, so the force-unwrap cannot trap.
        return layout(
            base: base, wheel: letters, buildable: buildable,
            themed: themed, dictionary: dictionary, rng: &rng, minimumPlaced: 1)!
    }

    private static func layout(
        base: String,
        wheel: [Character],
        buildable: Set<String>,
        themed: Set<String>,
        dictionary: WordDictionary,
        rng: inout SplitMix64,
        minimumPlaced: Int = 4
    ) -> WheelPuzzle? {
        // Grid candidates: COMMON words only (bonus acceptance stays broad,
        // but the crossword never demands arcana), shorts FIRST so the grid
        // lands as one long anchor over a bed of 3–4 letter words — the
        // on-ramp. Within a length: the world's own words, then everyday
        // frequency. Deterministic order = deterministic puzzle.
        func orderKey(_ word: String) -> (Int, Int, String) {
            (themed.contains(word) ? 0 : 1,
             dictionary.commonRank(of: word) ?? .max,
             word)
        }
        let shorts = buildable
            .filter { ($0.count == 3 || $0.count == 4) && $0 != base && dictionary.isCommon($0) }
            .sorted { a, b in
                if a.count != b.count { return a.count < b.count }
                return orderKey(a) < orderKey(b)
            }
        let longs = buildable
            .filter { $0.count >= 5 && $0 != base && dictionary.isCommon($0) }
            .sorted { a, b in
                if a.count != b.count { return a.count > b.count }
                return orderKey(a) < orderKey(b)
            }
        let candidates = shorts + longs

        var grid = [Point: Character]()
        // Directions already occupying each cell — a legal crossing shares a
        // cell between PERPENDICULAR words only. Without this, "kern" + "kerns"
        // colinearly merge into one gibberish row.
        var directions = [Point: Set<Bool>]()
        var placements = [Placement]()

        func canPlace(_ word: String, at origin: Point, across: Bool) -> Bool {
            var crosses = 0
            for (i, ch) in word.enumerated() {
                let p = across ? Point(origin.row, origin.col + i) : Point(origin.row + i, origin.col)
                if let existing = grid[p] {
                    guard existing == ch, directions[p]?.contains(across) != true else { return false }
                    crosses += 1
                } else {
                    // A fresh cell may not touch a parallel neighbor (words
                    // must only meet at genuine crossings).
                    let side1 = across ? Point(p.row - 1, p.col) : Point(p.row, p.col - 1)
                    let side2 = across ? Point(p.row + 1, p.col) : Point(p.row, p.col + 1)
                    if grid[side1] != nil || grid[side2] != nil { return false }
                }
            }
            // Ends must be open.
            let before = across ? Point(origin.row, origin.col - 1) : Point(origin.row - 1, origin.col)
            let after = across ? Point(origin.row, origin.col + word.count) : Point(origin.row + word.count, origin.col)
            guard grid[before] == nil, grid[after] == nil else { return false }
            return placements.isEmpty || crosses > 0
        }

        func place(_ word: String, at origin: Point, across: Bool) {
            for (i, ch) in word.enumerated() {
                let p = across ? Point(origin.row, origin.col + i) : Point(origin.row + i, origin.col)
                grid[p] = ch
                directions[p, default: []].insert(across)
            }
            placements.append(Placement(word: word, row: origin.row, col: origin.col, across: across))
        }

        place(base, at: Point(0, 0), across: true)

        let targetCount = 7
        for word in candidates where placements.count < targetCount {
            var done = false
            for placed in placements where !done {
                let anchorAcross = !placed.across
                for (ai, aChar) in placed.word.enumerated() where !done {
                    for (wi, wChar) in word.enumerated() where wChar == aChar && !done {
                        let anchor = cell(of: placed, index: ai)
                        let origin = anchorAcross
                            ? Point(anchor.row, anchor.col - wi)
                            : Point(anchor.row - wi, anchor.col)
                        if canPlace(word, at: origin, across: anchorAcross) {
                            place(word, at: origin, across: anchorAcross)
                            done = true
                        }
                    }
                }
            }
        }

        guard placements.count >= minimumPlaced else { return nil }

        // Normalize to a 0-based bounding box.
        let rowsRange = grid.keys.map(\.row)
        let colsRange = grid.keys.map(\.col)
        let minRow = rowsRange.min()!, minCol = colsRange.min()!
        let normalized = placements.map {
            Placement(word: $0.word, row: $0.row - minRow, col: $0.col - minCol, across: $0.across)
        }
        let placedWords = Set(normalized.map(\.word))
        let par = placedWords.reduce(0) { $0 + Scoring.points(forLength: $1.count) }
        return WheelPuzzle(
            wheelLetters: wheel,
            placements: normalized,
            bonusWords: buildable.subtracting(placedWords),
            parPoints: par,
            rows: rowsRange.max()! - minRow + 1,
            cols: colsRange.max()! - minCol + 1,
            starters: pickStarters(from: normalized, rng: &rng)
        )
    }

    /// A couple of pre-revealed letters spread across distinct words, so the
    /// first find is never a cold start. Drawn from the rng ONLY on the
    /// success path — a failed layout attempt must not consume draws, or
    /// every later seed's board would shift.
    private static func pickStarters(
        from placements: [Placement], rng: inout SplitMix64
    ) -> [Starter] {
        let target = placements.count >= 6 ? 3 : 2
        var starters = [Starter]()
        var used = Set<Point>()
        for placement in placements.shuffled(using: &rng) where starters.count < target {
            let word = Array(placement.word)
            let start = Int(rng.next() % UInt64(word.count))
            // Walk offsets from a random start so a crossing cell already
            // used by another word's starter never wastes the slot.
            for step in 0..<word.count {
                let index = (start + step) % word.count
                let p = cell(of: placement, index: index)
                if used.insert(p).inserted {
                    starters.append(Starter(row: p.row, col: p.col, letter: word[index]))
                    break
                }
            }
        }
        return starters
    }

    private static func cell(of placement: Placement, index: Int) -> Point {
        placement.across
            ? Point(placement.row, placement.col + index)
            : Point(placement.row + index, placement.col)
    }

    struct Point: Hashable {
        let row: Int
        let col: Int
        init(_ row: Int, _ col: Int) { self.row = row; self.col = col }
    }
}
