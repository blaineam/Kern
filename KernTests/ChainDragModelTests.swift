import KernCore
import Testing
@testable import Kern

@Suite struct ChainDragModelTests {
    // 0  1  2  3
    // 4  5  6  7
    // 8  9 10 11
    // 12 13 14 15
    @Test func adjacencyIsEightWayWithoutWrapping() {
        #expect(ChainDragModel.adjacent(5, 0, size: 4))
        #expect(ChainDragModel.adjacent(5, 10, size: 4))
        #expect(ChainDragModel.adjacent(5, 6, size: 4))
        #expect(ChainDragModel.adjacent(5, 1, size: 4))
        #expect(!ChainDragModel.adjacent(5, 5, size: 4), "a tile is not its own neighbour")
        #expect(!ChainDragModel.adjacent(3, 4, size: 4), "row end must not wrap to next row start")
        #expect(!ChainDragModel.adjacent(7, 8, size: 4))
        #expect(!ChainDragModel.adjacent(0, 2, size: 4))
        #expect(!ChainDragModel.adjacent(0, 8, size: 4))
    }

    @Test func dragStartsExtendsAndIgnoresIllegalMoves() {
        var drag = ChainDragModel()
        #expect(!drag.isActive)
        drag.touch(5, size: 4)
        #expect(drag.path == [5])
        drag.touch(5, size: 4)            // still on the same tile
        #expect(drag.path == [5])
        drag.touch(6, size: 4)
        drag.touch(15, size: 4)           // not adjacent to 6
        #expect(drag.path == [5, 6])
        drag.touch(10, size: 4)
        drag.touch(5, size: 4)            // adjacent, but already used (and not the previous tile)
        #expect(drag.path == [5, 6, 10])
        #expect(drag.isActive)
    }

    @Test func backtrackingOntoThePreviousTileRetractsOneStep() {
        var drag = ChainDragModel()
        for i in [0, 1, 2, 7] { drag.touch(i, size: 4) }
        #expect(drag.path == [0, 1, 2, 7])
        drag.touch(2, size: 4)
        #expect(drag.path == [0, 1, 2])
        drag.touch(1, size: 4)
        #expect(drag.path == [0, 1])
        drag.touch(6, size: 4)            // continue in a new direction
        #expect(drag.path == [0, 1, 6])
        drag.clear()
        #expect(drag.path.isEmpty)
        #expect(!drag.isActive)
    }

    @Test func theWordIsSpelledFromThePuzzleTiles() throws {
        let dictionary = try WordDictionary()
        let chain = ChainPuzzle.generate(seed: 7, dictionary: dictionary)
        let word = try #require(chain.allWords.min { ($0.count, $0) < ($1.count, $1) })
        let path = try #require(chain.path(for: word))
        var drag = ChainDragModel()
        for index in path { drag.touch(index, size: chain.size) }
        #expect(drag.path == path, "a real word's path must be drawable tile by tile")
        #expect(drag.word(in: chain) == word)
    }
}
