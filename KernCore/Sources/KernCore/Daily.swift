import Foundation

/// The one entry point the app uses for daily boards: same day, same puzzles,
/// same world, everywhere — no server.
public enum Daily {
    public struct Board: Sendable {
        public let mode: GameMode
        public let world: WorldID
        public let chain: ChainPuzzle?
        public let wheel: WheelPuzzle?
        public let search: SearchPuzzle?

        public var parPoints: Int {
            chain?.parPoints ?? wheel?.parPoints ?? search?.parPoints ?? 0
        }

        /// How many words par asks for. Quality is counted in points; the
        /// clock is counted in finds, and only the board knows how many of
        /// those its par is worth.
        public var parWords: Int {
            chain?.parWords ?? wheel?.parWords ?? search?.parWords ?? 0
        }
    }

    public static func board(
        mode: GameMode,
        day: Date = .now,
        dictionary: WordDictionary,
        calendar: Calendar = .current
    ) -> Board {
        let seed = DailySeed.seed(mode: mode, day: day, calendar: calendar)
        let world = WorldID.ofDay(day, calendar: calendar)
        return build(mode: mode, world: world, seed: seed, dictionary: dictionary)
    }

    /// Free play: endless boards in whatever world the player chose. Any seed
    /// works — free boards carry no cross-player contract, only the engine's
    /// same generators and par. `recent` carries the words of the board this
    /// one replaces, so an hour of "Next puzzle" doesn't circle the same
    /// vocabulary; dailies never pass it, and so stay identical worldwide.
    public static func freeBoard(
        mode: GameMode,
        world: WorldID,
        seed: UInt64,
        dictionary: WordDictionary,
        avoiding recent: Set<String> = []
    ) -> Board {
        build(mode: mode, world: world, seed: seed, dictionary: dictionary, recent: recent)
    }

    private static func build(
        mode: GameMode, world: WorldID, seed: UInt64, dictionary: WordDictionary,
        recent: Set<String> = []
    ) -> Board {
        switch mode {
        case .chain:
            Board(mode: mode, world: world,
                  chain: .generate(seed: seed, dictionary: dictionary), wheel: nil, search: nil)
        case .wheel:
            Board(mode: mode, world: world,
                  chain: nil,
                  wheel: .generate(seed: seed, world: world, dictionary: dictionary,
                                   avoiding: recent),
                  search: nil)
        case .search:
            Board(mode: mode, world: world,
                  chain: nil, wheel: nil,
                  search: .generate(seed: seed, world: world, dictionary: dictionary,
                                    avoiding: recent))
        }
    }

    /// The words a finished board showed — what the next free board should
    /// steer away from.
    public static func shownWords(_ board: Board) -> Set<String> {
        if let wheel = board.wheel { return Set(wheel.placements.map(\.word)) }
        if let search = board.search { return Set(search.placements.map(\.word)) }
        return []
    }
}
