import KernCore
import XCTest

/// Search: a real straight-line drag finds a word; found chips define it;
/// a staged full solve completes the daily and the menu flips to endless play.
final class SearchUITests: KernUITestCase {
    private var puzzle: SearchPuzzle { Oracle.search }

    /// Screen coordinate of a grid cell's centre, from the square grid's frame.
    private func cell(row: Int, col: Int) -> XCUICoordinate {
        let side = element("search.grid").frame.width / CGFloat(puzzle.size)
        return point(in: element("search.grid"),
                     x: (CGFloat(col) + 0.5) * side, y: (CGFloat(row) + 0.5) * side)
    }

    func testGridLettersAreReadable() {
        launch()
        open(.search)
        // One "Letter grid" container holding the letters, each read as itself.
        // (The grid's label used to be stamped onto all 64 letters, so VoiceOver
        // read "Letter grid" 64 times and never a letter.)
        let grid = element("search.grid")
        XCTAssertEqual(grid.label, "Letter grid")
        XCTAssertEqual(grid.frame.width, grid.frame.height, accuracy: 1, "grid is square")
        let letters = textLabels(under: grid)
        XCTAssertEqual(letters, puzzle.letters.map { String($0).uppercased() })
    }

    private func dragOut(_ placement: SearchPuzzle.Placement) {
        let last = placement.word.count - 1
        drag(from: cell(row: placement.row, col: placement.col),
             to: cell(row: placement.row + placement.dr * last, col: placement.col + placement.dc * last))
    }

    func testRealDragFindsWord() {
        launch()
        open(.search)
        let total = Set(puzzle.placements.map(\.word)).count
        XCTAssertEqual(text("search.foundCount").label, "0 of \(total) found")
        XCTAssertFalse(text("search.tapHint").exists, "definition hint shown before anything is found")

        let placement = Oracle.searchPlacements.first { !$0.word.contains("q") } ?? Oracle.searchPlacements[0]
        let chip = button("search.word.\(placement.word.uppercased())")
        XCTAssertEqual(chip.label, placement.word)

        dragOut(placement)
        wait(text("search.foundCount"), label: "label == %@", "1 of \(total) found")
        wait(chip, label: "label == %@", "\(placement.word), found")
        let points = Scoring.points(forLength: placement.word.count)
        XCTAssertEqual(text("search.parPoints").label, "\(points) of \(puzzle.parPoints) par points")
        assertAppears(text("search.tapHint"))

        // Dragging the same word again is quietly ignored.
        dragOut(placement)
        XCTAssertEqual(text("search.foundCount").label, "1 of \(total) found")

        // A found chip opens the dictionary.
        chip.tap()
        let sheet = element("definition.sheet")
        assertAppears(sheet)
        app.swipeDown(velocity: .fast)
        waitGone(sheet)
        XCTAssertTrue(text("search.foundCount").isHittable)
    }

    func testMissedDragFindsNothing() {
        launch()
        open(.search)
        // A two-cell sweep along the top row is never a hidden word (all are 4+ letters).
        drag(from: cell(row: 0, col: 0), to: cell(row: 0, col: 1))
        let total = Set(puzzle.placements.map(\.word)).count
        XCTAssertEqual(text("search.foundCount").label, "0 of \(total) found")
        XCTAssertEqual(text("search.parPoints").label, "0 of \(puzzle.parPoints) par points")
    }

    func testHintDecrements() {
        launch()
        open(.search)
        let hint = button("game.hint")
        XCTAssertEqual(hint.label, "Hint, 3 remaining")
        hint.tap()
        wait(hint, label: "label == %@", "Hint, 2 remaining")
    }

    func testDemoSolveCompletesDailyThenFreePlay() {
        // -KernDemoSolve without a route stages every word on the real daily and persists it.
        launch(extra: ["-KernDemoSolve", "999"])
        open(.search)
        let card = text("complete.card")
        assertAppears(card, timeout: 15)
        XCTAssertEqual(text("complete.detail").label, "Every word, found.")
        XCTAssertFalse(element("complete.parBadge").exists, "Search completes only at par: no badge")
        XCTAssertEqual(button("complete.continue").label, "Keep playing")

        button("complete.home").tap()
        let door = button("home.mode.search")
        wait(door, label: "label CONTAINS %@", "Daily solved")
        XCTAssertTrue(element("home.mode.search.solvedBadge").exists)

        // A solved daily's door opens endless play. The demo flag stages that
        // board solved too, so the card now offers the NEXT free puzzle.
        door.tap()
        assertAppears(app.navigationBars["Search"])
        assertAppears(text("complete.card"), timeout: 20)
        XCTAssertEqual(button("complete.continue").label, "Next puzzle", "solved door did not route to free play")
    }
}
