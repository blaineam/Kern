import KernCore
import SwiftUI
import Testing
import UIKit
@testable import Kern

private func world() -> World { WorldCatalog.ocean }

@MainActor
private func wheelPuzzle(seed: UInt64 = 5) throws -> WheelPuzzle {
    let board = Daily.freeBoard(mode: .wheel, world: .ocean, seed: seed, dictionary: Fixtures.dictionary)
    return try #require(board.wheel)
}

@MainActor
private func chainPuzzle(seed: UInt64 = 5) throws -> ChainPuzzle {
    let board = Daily.freeBoard(mode: .chain, world: .ocean, seed: seed, dictionary: Fixtures.dictionary)
    return try #require(board.chain)
}

// MARK: Letter wheel geometry

@Suite @MainActor struct LetterWheelGeometryTests {
    private func wheel(_ letters: String, arrangement: [Int]? = nil, hint: [Int]? = nil) -> LetterWheelView {
        let chars = Array(letters)
        return LetterWheelView(
            letters: chars, arrangement: arrangement ?? Array(chars.indices), world: world(),
            isEnabled: true, hintNodes: hint, onWordChanged: { _ in }, onSubmit: { _ in })
    }

    @Test func nodesSitOnTheRingStartingAtTheTop() {
        let center = CGPoint(x: 100, y: 100)
        let p = wheel("tide").nodePositions(center: center, radius: 50)
        #expect(p.count == 4)
        func near(_ a: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool { abs(a.x - x) < 1e-9 && abs(a.y - y) < 1e-9 }
        #expect(near(p[0], 100, 50), "first slot is twelve o'clock")
        #expect(near(p[1], 150, 100), "then clockwise")
        #expect(near(p[2], 100, 150))
        #expect(near(p[3], 50, 100))
        for point in p {
            #expect(abs(hypot(point.x - center.x, point.y - center.y) - 50) < 1e-9)
        }
    }

    @Test func arrangementShufflesSlotsAndShortListsFallBackToTheIndex() {
        let center = CGPoint(x: 0, y: 0)
        let plain = wheel("tide").nodePositions(center: center, radius: 10)
        let shuffled = wheel("tide", arrangement: [2, 0, 1, 3]).nodePositions(center: center, radius: 10)
        #expect(abs(shuffled[0].x - plain[2].x) < 1e-9 && abs(shuffled[0].y - plain[2].y) < 1e-9)
        #expect(abs(shuffled[3].x - plain[3].x) < 1e-9)
        let short = wheel("tide", arrangement: [1]).nodePositions(center: center, radius: 10)
        #expect(abs(short[0].x - plain[1].x) < 1e-9, "listed index uses its slot")
        #expect(abs(short[2].x - plain[2].x) < 1e-9 && abs(short[2].y - plain[2].y) < 1e-9,
                "unlisted indexes keep their own slot")
        #expect(wheel("").nodePositions(center: center, radius: 10).isEmpty)
    }

    @Test func hitTestingPicksTheNearestNodeWithinReach() {
        let view = wheel("tide")
        let positions = view.nodePositions(center: CGPoint(x: 100, y: 100), radius: 50)
        #expect(view.nodeIndex(at: CGPoint(x: 100, y: 52), positions: positions, hitRadius: 10) == 0)
        #expect(view.nodeIndex(at: CGPoint(x: 148, y: 100), positions: positions, hitRadius: 10) == 1)
        #expect(view.nodeIndex(at: CGPoint(x: 100, y: 100), positions: positions, hitRadius: 10) == nil,
                "the hub touches nothing")
        #expect(view.nodeIndex(at: CGPoint(x: 100, y: 62), positions: positions, hitRadius: 10) == nil)
        // Two nodes in reach: the closer one wins.
        let crowded = [CGPoint(x: 0, y: 0), CGPoint(x: 8, y: 0)]
        #expect(view.nodeIndex(at: CGPoint(x: 6, y: 0), positions: crowded, hitRadius: 10) == 1)
        #expect(view.nodeIndex(at: CGPoint(x: 1, y: 0), positions: crowded, hitRadius: 10) == 0)
        #expect(view.nodeIndex(at: .zero, positions: [], hitRadius: 10) == nil)
    }
}

// MARK: Crossword grid

@Suite @MainActor struct WheelGridGeometryTests {
    private func grid(_ puzzle: WheelPuzzle, filled: Set<Int> = []) -> WheelGridView {
        WheelGridView(puzzle: puzzle, filled: filled, world: world())
    }

    @Test func tilesFillTheSpaceButStayWithinTheirBounds() throws {
        let view = grid(try wheelPuzzle())
        let tiny = view.tileSide(in: CGSize(width: 20, height: 20), spacing: 4)
        #expect(tiny == 10, "never smaller than a tappable sliver")
        let roomy = view.tileSide(in: CGSize(width: 2_000, height: 2_000), spacing: 4)
        #expect(roomy == 44, "compact width caps the tile")
        let mid = view.tileSide(in: CGSize(width: 120, height: 5_000), spacing: 4)
        let puzzle = try wheelPuzzle()
        let expected = (120 - 4 * CGFloat(puzzle.cols - 1)) / CGFloat(puzzle.cols)
        #expect(mid == max(min(expected, 44), 10), "width is the binding side here")
    }

    @Test func everyPlacementLetterLandsOnItsCellAndSharedCellsListBothWords() throws {
        let puzzle = try wheelPuzzle()
        let specs = grid(puzzle).cellSpecs()
        var expectedCells = Set<WheelGridView.Cell>()
        for (index, placement) in puzzle.placements.enumerated() {
            for (offset, letter) in placement.word.enumerated() {
                let cell = placement.across
                    ? WheelGridView.Cell(row: placement.row, col: placement.col + offset)
                    : WheelGridView.Cell(row: placement.row + offset, col: placement.col)
                expectedCells.insert(cell)
                let spec = try #require(specs[cell])
                #expect(spec.letter == letter, "crossing words agree on a shared letter")
                #expect(spec.placements.contains(index))
                #expect(spec.delay <= Double(offset) * 0.05 + 1e-12, "a shared cell reveals with the earliest word")
            }
        }
        #expect(Set(specs.keys) == expectedCells)
        let totalLetters = puzzle.placements.reduce(0) { $0 + $1.word.count }
        #expect(specs.values.reduce(0) { $0 + $1.placements.count } == totalLetters,
                "every letter of every word is accounted for exactly once")
    }

    @Test func gridLaysOutAtEveryCanvasWithAndWithoutSolvedWords() throws {
        let puzzle = try wheelPuzzle()
        let all = Set(puzzle.placements.indices)
        for canvas in Canvas.all {
            for filled in [Set<Int>(), all, Set([0])] {
                let view = WheelGridView(
                    puzzle: puzzle, filled: filled, world: world(),
                    hintedPlacement: filled.isEmpty ? 0 : nil, onDefine: { _ in })
                    .environment(\.horizontalSizeClass, canvas.regular ? .regular : .compact)
                let hosted = HostedView(view, size: canvas.size)
                let fit = hosted.fitting(canvas.size)
                #expect(fit.width.isFinite && fit.height.isFinite, "\(canvas.name)")
                hosted.tearDown()
            }
        }
    }
}

// MARK: Chain board

@Suite @MainActor struct ChainBoardGeometryTests {
    private func board(_ puzzle: ChainPuzzle) -> ChainBoardView {
        ChainBoardView(
            puzzle: puzzle, world: world(), drag: .constant(ChainDragModel()),
            pulsingTiles: [], hintPath: nil, isEnabled: true,
            onPathChanged: { _ in }, onRelease: {})
    }

    @Test func tileCentersTileTheSquare() throws {
        let view = board(try chainPuzzle())
        let cell: CGFloat = 80
        #expect(view.center(of: 0, cell: cell) == CGPoint(x: 40, y: 40))
        #expect(view.center(of: 3, cell: cell) == CGPoint(x: 280, y: 40))
        #expect(view.center(of: 4, cell: cell) == CGPoint(x: 40, y: 120))
        #expect(view.center(of: 15, cell: cell) == CGPoint(x: 280, y: 280))
    }

    @Test func touchesCountOnlyNearATilesCenter() throws {
        let view = board(try chainPuzzle())
        let side: CGFloat = 320  // 80pt cells
        #expect(view.tileIndex(at: CGPoint(x: 40, y: 40), side: side) == 0)
        #expect(view.tileIndex(at: CGPoint(x: 280, y: 280), side: side) == 15)
        #expect(view.tileIndex(at: CGPoint(x: 120, y: 200), side: side) == 9)
        // The cell corner is outside the 0.38-cell hit circle: diagonals can't clip.
        #expect(view.tileIndex(at: CGPoint(x: 79, y: 79), side: side) == nil)
        #expect(view.tileIndex(at: CGPoint(x: 40 + 30, y: 40), side: side) == 0)
        #expect(view.tileIndex(at: CGPoint(x: 40 + 31, y: 40), side: side) == nil)
        #expect(view.tileIndex(at: CGPoint(x: -5, y: 40), side: side) == nil)
        #expect(view.tileIndex(at: CGPoint(x: 40, y: 321), side: side) == nil)
        #expect(view.tileIndex(at: CGPoint(x: 400, y: 400), side: side) == nil)
    }

    @Test func boardLaysOutSquareAtEveryCanvas() throws {
        let puzzle = try chainPuzzle()
        let path = try #require(puzzle.allWords.sorted().first.flatMap(puzzle.path(for:)))
        var drag = ChainDragModel()
        for tile in path { drag.touch(tile, size: puzzle.size) }
        for canvas in Canvas.all {
            let view = ChainBoardView(
                puzzle: puzzle, world: world(), drag: .constant(drag),
                pulsingTiles: [path[0]], hintPath: path, nudgeTile: path.last,
                isEnabled: false, onPathChanged: { _ in }, onRelease: {})
                .environment(\.horizontalSizeClass, canvas.regular ? .regular : .compact)
            let hosted = HostedView(view, size: canvas.size)
            let fit = hosted.fitting(canvas.size)
            #expect(fit.width.isFinite && fit.height.isFinite, "\(canvas.name)")
            hosted.tearDown()
        }
    }
}

// MARK: Found tray

@Suite @MainActor struct ChainFoundTrayTests {
    private func found(_ words: [(String, Int, Resonance.Tier?)]) -> [GameSession.Found] {
        words.map { GameSession.Found(word: $0.0, points: $0.1, resonance: $0.2, isBonus: false) }
    }

    @Test func trayLaysOutEmptyShortAndOverflowingWithAnyHeightCap() {
        let words = found([
            ("tide", 1, nil), ("reef", 1, .common), ("kraken", 3, .rare),
            ("leviathan", 5, nil), ("ebb", 1, nil), ("anemone", 4, .common),
        ])
        let many = found((0..<60).map { ("word\(String(UnicodeScalar(97 + $0 % 26)!))\($0)", 1 + $0 % 5, nil) })
        for canvas in Canvas.all {
            for list in [[], words, many] {
                for cap in [CGFloat(150), 600] {
                    let tray = ChainFoundTray(
                        found: list, world: world(), maxHeight: cap, onDefine: { _ in })
                    let hosted = HostedView(tray, size: canvas.size)
                    let fit = hosted.fitting(canvas.size)
                    #expect(fit.height.isFinite && fit.width.isFinite, "\(canvas.name) cap \(cap)")
                    hosted.tearDown()
                }
            }
        }
    }

    @Test func flowLayoutWrapsRowsLikeText() throws {
        func size(width: CGFloat) throws -> CGSize {
            let content = ChainFlowLayout(spacing: 10) {
                ForEach(0..<6, id: \.self) { _ in Color.red.frame(width: 100, height: 20) }
            }
            .frame(width: width)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 1
            return try #require(renderer.uiImage).size
        }
        // 3 chips per 340pt row (3*100 + 2*10 = 320), 2 rows -> 20 + 10 + 20.
        #expect(abs(try size(width: 340).height - 50) < 1)
        // One chip per row at 100pt: 6 rows.
        #expect(abs(try size(width: 100).height - (6 * 20 + 5 * 10)) < 1)
        // Everything on one line when there is room.
        #expect(abs(try size(width: 700).height - 20) < 1)
    }
}
