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
    }

    public static func board(
        mode: GameMode,
        day: Date = .now,
        dictionary: WordDictionary,
        calendar: Calendar = .current
    ) -> Board {
        let seed = DailySeed.seed(mode: mode, day: day, calendar: calendar)
        let world = WorldID.ofDay(day, calendar: calendar)
        switch mode {
        case .chain:
            return Board(mode: mode, world: world,
                         chain: .generate(seed: seed, dictionary: dictionary), wheel: nil, search: nil)
        case .wheel:
            return Board(mode: mode, world: world,
                         chain: nil, wheel: .generate(seed: seed, dictionary: dictionary), search: nil)
        case .search:
            return Board(mode: mode, world: world,
                         chain: nil, wheel: nil,
                         search: .generate(seed: seed, world: world, dictionary: dictionary))
        }
    }
}
