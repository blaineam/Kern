import KernCore

/// Pure state for one Chain drag: the tile path so far, with adjacency and
/// no-reuse enforced at the moment of extension. Geometry (which tile a touch
/// lands on) stays in the board view; this model only reasons about indices,
/// which keeps the rules testable and the gesture handler thin.
struct ChainDragModel: Equatable {
    private(set) var path: [Int] = []

    var isActive: Bool { !path.isEmpty }

    /// The word the current path spells ("qu" tiles contribute two letters).
    func word(in puzzle: ChainPuzzle) -> String {
        path.map { ChainPuzzle.spelled(puzzle.letters[$0]) }.joined()
    }

    /// The touch reached `index`: start, extend, or retract the path.
    /// Dragging back onto the previous tile undoes one step (the
    /// Boggle-lineage correction gesture); anything non-adjacent or already
    /// used is ignored.
    mutating func touch(_ index: Int, size: Int) {
        guard let last = path.last else {
            path = [index]
            return
        }
        if index == last { return }
        if path.count >= 2, index == path[path.count - 2] {
            path.removeLast()
            return
        }
        guard !path.contains(index), Self.adjacent(last, index, size: size) else { return }
        path.append(index)
    }

    mutating func clear() {
        path = []
    }

    /// 8-direction adjacency on a row-major square grid.
    static func adjacent(_ a: Int, _ b: Int, size: Int) -> Bool {
        let dr = abs(a / size - b / size)
        let dc = abs(a % size - b % size)
        return dr <= 1 && dc <= 1 && !(dr == 0 && dc == 0)
    }
}
