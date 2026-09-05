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
    /// The work par asks for: every crossword slot has to be filled, so the
    /// count of placements is the count of finds. Bonus words are extra credit
    /// on quality, never on the clock.
    public var parWords: Int { placements.count }
    public let rows: Int
    public let cols: Int
    /// Seeded, so every player's daily shows the same starter letters.
    public let starters: [Starter]

    /// `recent` is the handful of words the player just saw. It only ever
    /// nudges — a recent word is the last pick, never a banned one — and it
    /// defaults to empty, so dailies and shared seeds stay byte-identical for
    /// everyone. Free play passes the board it is replacing.
    public static func generate(
        seed: UInt64, world: WorldID? = nil, dictionary: WordDictionary,
        avoiding recent: Set<String> = []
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
        let bases = themedLeads ? themedBases + reservoir : reservoir + themedBases
        // The anchor is the most memorable word on a board — seeing "herring"
        // twice in one sitting is what repetition feels like. Try every fresh
        // anchor before reaching for one the player just had. A stable
        // partition, so an empty `recent` leaves the order exactly as it was.
        let ordered = recent.isEmpty
            ? bases
            : bases.filter { !recent.contains($0) } + bases.filter { recent.contains($0) }
        for (attempt, base) in ordered.enumerated() {
            let letters = Array(base).shuffled(using: &rng)
            let buildable = dictionary.words(fromLetters: letters)
            guard buildable.count >= 12 else { continue }
            if let puzzle = layout(
                base: base, wheel: letters, buildable: buildable,
                themed: themed, recent: recent, dictionary: dictionary,
                localSeed: layoutSeed(seed, base: base, attempt: attempt)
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
            base: base, wheel: letters, buildable: buildable, themed: themed,
            recent: recent, dictionary: dictionary,
            localSeed: layoutSeed(seed, base: base, attempt: ordered.count),
            minimumPlaced: 1)!
    }

    /// A layout's own stream, mixed from the board seed, the anchor word, and
    /// which attempt this is. Two consequences that matter: a failed layout
    /// can never shift the boards that follow it (the caller's stream is
    /// untouched), and the mix is pure arithmetic — no `Hasher`, whose seed
    /// changes every launch and would break the daily contract.
    private static func layoutSeed(_ seed: UInt64, base: String, attempt: Int) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325  // FNV-1a, 64-bit
        for byte in base.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }
        return seed ^ hash &+ UInt64(attempt) &* 0x9E37_79B9_7F4A_7C15
    }

    private static func layout(
        base: String,
        wheel: [Character],
        buildable: Set<String>,
        themed: Set<String>,
        recent: Set<String>,
        dictionary: WordDictionary,
        localSeed: UInt64,
        minimumPlaced: Int = 4
    ) -> WheelPuzzle? {
        var rng = SplitMix64(seed: localSeed)

        // Grid candidates bucketed BY LENGTH — COMMON words only (bonus
        // acceptance stays broad, but the crossword never demands arcana).
        // Ordering inside a bucket is everyday frequency, and it is a
        // preference, not a queue: taking the top of the list every time is
        // exactly what made "are", "eat" and "set" show up on one board in six.
        var pools = [Int: [String]]()
        for word in buildable
        where word != base && word.count >= 3 && dictionary.isCommon(word) {
            pools[word.count, default: []].append(word)
        }
        for (length, words) in pools {
            pools[length] = words.sorted { a, b in
                let ra = dictionary.commonRank(of: a) ?? .max
                let rb = dictionary.commonRank(of: b) ?? .max
                return ra == rb ? a < b : ra < rb
            }
        }

        /// A uniform draw in [0, 1) — 53 bits, so the weighting is the same
        /// arithmetic on every device.
        func unit() -> Double {
            Double(rng.next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
        }

        /// Take a word of `length`, favouring familiar words without ever
        /// making them a foregone conclusion. Weight comes from the word's own
        /// everyday-frequency rank, not its position in the list: "are" leads
        /// the field but wins a small fraction of the time, while rank-17,000
        /// curios like "rei" stay the long shots they should be. The world's
        /// own vocabulary gets a boost; a word the player just saw gets pushed
        /// to the back. Drawing consumes the candidate, so the loop always
        /// terminates.
        func draw(length: Int) -> String? {
            guard var words = pools[length], !words.isEmpty else { return nil }
            var weights = [Double]()
            weights.reserveCapacity(words.count)
            for word in words {
                let rank = dictionary.commonRank(of: word) ?? 50_000
                var weight = 1 / (1 + Double(rank) / 1_200)
                if themed.contains(word) { weight *= 3 }
                if recent.contains(word) { weight *= 0.08 }
                weights.append(weight)
            }
            var target = unit() * weights.reduce(0, +)
            var chosen = words.count - 1
            for (index, weight) in weights.enumerated() {
                target -= weight
                if target <= 0 {
                    chosen = index
                    break
                }
            }
            let word = words.remove(at: chosen)
            pools[length] = words
            return word
        }

        var grid = [Point: Character]()
        // Directions already occupying each cell — a legal crossing shares a
        // cell between PERPENDICULAR words only. Without this, "kern" + "kerns"
        // colinearly merge into one gibberish row.
        var directions = [Point: Set<Bool>]()
        var placements = [Placement]()
        // Tiles shrink to fit whatever box the words make, so the box is a
        // readability budget: 11 is what the old bed-of-threes layout already
        // reached at its widest, and the richer mix may not exceed it.
        let maxSpan = 11
        var minRow = 0, maxRow = 0, minCol = 0, maxCol = 0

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
            guard fitsBox(word, at: origin, across: across) else { return false }
            return placements.isEmpty || crosses > 0
        }

        func fitsBox(_ word: String, at origin: Point, across: Bool) -> Bool {
            let endRow = across ? origin.row : origin.row + word.count - 1
            let endCol = across ? origin.col + word.count - 1 : origin.col
            let rows = max(maxRow, endRow) - min(minRow, origin.row) + 1
            let cols = max(maxCol, endCol) - min(minCol, origin.col) + 1
            return rows <= maxSpan && cols <= maxSpan
        }

        func place(_ word: String, at origin: Point, across: Bool) {
            for (i, ch) in word.enumerated() {
                let p = across ? Point(origin.row, origin.col + i) : Point(origin.row + i, origin.col)
                grid[p] = ch
                directions[p, default: []].insert(across)
                minRow = min(minRow, p.row); maxRow = max(maxRow, p.row)
                minCol = min(minCol, p.col); maxCol = max(maxCol, p.col)
            }
            placements.append(Placement(word: word, row: origin.row, col: origin.col, across: across))
        }

        /// Every legal home for `word`, then one of them at random. The old
        /// first-fit rule meant a repeated anchor rebuilt the identical grid;
        /// choosing among the fits varies the shape as well as the words.
        func attemptPlacement(_ word: String) -> Bool {
            var options = [Point: Bool]()
            for placed in placements {
                let across = !placed.across
                for (ai, aChar) in placed.word.enumerated() {
                    for (wi, wChar) in word.enumerated() where wChar == aChar {
                        let anchor = cell(of: placed, index: ai)
                        let origin = across
                            ? Point(anchor.row, anchor.col - wi)
                            : Point(anchor.row - wi, anchor.col)
                        guard options[origin] == nil, canPlace(word, at: origin, across: across)
                        else { continue }
                        options[origin] = across
                    }
                }
            }
            guard !options.isEmpty else { return false }
            // Shape varies, but not at the cost of legibility: a fit that
            // grows the bounding box is weighted down, because every extra
            // column shrinks every tile on screen.
            let ordered = options.sorted {
                ($0.key.row, $0.key.col) < ($1.key.row, $1.key.col)
            }
            let span = max(maxRow - minRow, maxCol - minCol)
            let weights = ordered.map { option -> Double in
                let endRow = option.value ? option.key.row : option.key.row + word.count - 1
                let endCol = option.value ? option.key.col + word.count - 1 : option.key.col
                let rows = max(maxRow, endRow) - min(minRow, option.key.row)
                let cols = max(maxCol, endCol) - min(minCol, option.key.col)
                return 1 / (1 + Double(max(max(rows, cols) - span, 0)))
            }
            var target = unit() * weights.reduce(0, +)
            var chosen = ordered.count - 1
            for (index, weight) in weights.enumerated() {
                target -= weight
                if target <= 0 {
                    chosen = index
                    break
                }
            }
            place(word, at: ordered[chosen].key, across: ordered[chosen].value)
            return true
        }

        /// Lengths to try for one slot: the wish, then outward — nearest
        /// first, longer before shorter on a tie, so a board that runs out of
        /// fives reaches for a six before falling back to a three.
        func fallbackOrder(from wish: Int) -> [Int] {
            pools.keys.sorted { a, b in
                let da = abs(a - wish), db = abs(b - wish)
                return da == db ? a > b : da < db
            }
        }

        func fillSlot(preferring wish: Int) -> Bool {
            for length in fallbackOrder(from: wish) {
                var tries = 0
                while tries < 8, let word = draw(length: length) {
                    tries += 1
                    if attemptPlacement(word) { return true }
                }
            }
            return false
        }

        /// The length a slot asks for. Weighted toward 4s and 5s — the mix the
        /// old ordering could never reach, because sorting shorts by length
        /// ascending filled every slot with threes before a four was tried.
        func wishedLength() -> Int {
            let choices: [(length: Int, weight: Double)] = [(3, 1), (4, 3), (5, 3), (6, 1.2)]
            var target = unit() * choices.reduce(0) { $0 + $1.weight }
            for choice in choices {
                target -= choice.weight
                if target <= 0 { return choice.length }
            }
            return 4
        }

        place(base, at: Point(0, 0), across: true)

        let targetCount = 7
        // Two of the six free slots are reserved for short words, so the
        // on-ramp survives whatever the mix asks for. The wishes then run
        // longest-first: a long word needs the room while the box is still
        // empty, and a three-letter word fits almost anywhere at the end.
        var wishes = [3, rng.next().isMultiple(of: 2) ? 3 : 4]
        while wishes.count < targetCount - 1 { wishes.append(wishedLength()) }
        wishes.sort(by: >)

        for wish in wishes where placements.count < targetCount {
            _ = fillSlot(preferring: wish)
        }
        // A wished length that ran dry must not leave the board thin.
        while placements.count < targetCount, fillSlot(preferring: 3) {}

        guard placements.count >= minimumPlaced else { return nil }

        // Normalize to a 0-based bounding box — the extents `place` tracked.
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
            rows: maxRow - minRow + 1,
            cols: maxCol - minCol + 1,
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
