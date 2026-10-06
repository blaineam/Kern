import KernCore
import XCTest

/// Chain: submits, duplicates, a real straight drag, Finish short of par,
/// and Keep playing into endless boards.
final class ChainUITests: KernUITestCase {
    private var puzzle: ChainPuzzle { Oracle.chain }

    private func openChain() {
        launch()
        open(.chain)
    }

    func testSubmitWordUpdatesScoreAndTray() {
        openChain()
        XCTAssertEqual(text("chain.score").label, "0")
        XCTAssertEqual(text("chain.foundCount").label, "0 found")
        let word = Oracle.chainWords[0]
        submit(word)
        wait(text("chain.foundCount"), label: "label == %@", "1 found")
        let points = Scoring.points(forLength: word.count)
        wait(text("chain.score"), label: "label == %@", "\(points)")
        let chip = element("chain.tray.\(word)")
        assertAppears(chip)
        XCTAssertTrue(chip.label.hasPrefix("\(word), \(points) points"), "tray chip '\(chip.label)'")
        let percent = Int((min(1, Double(points) / Double(puzzle.parPoints)) * 100).rounded())
        XCTAssertEqual(element("chain.progress").value as? String, "\(percent) percent")

        // Tray chips define their word.
        chip.tap()
        assertAppears(element("definition.sheet"))
    }

    func testDuplicateAndBogusWordsNotCounted() {
        openChain()
        let word = Oracle.chainWords[0]
        submit(word)
        wait(text("chain.foundCount"), label: "label == %@", "1 found")
        submit(word, "zzzq")
        XCTAssertEqual(text("chain.foundCount").label, "1 found")
        XCTAssertEqual(text("chain.score").label, "\(Scoring.points(forLength: word.count))")
    }

    func testRealStraightDragFindsWord() throws {
        // The pinned day was chosen for this: its board has a straight-line word.
        let straight = try XCTUnwrap(Oracle.straightChainWord, "pinned day lost its straight Chain word")
        openChain()
        let tiles = element("chain.board").staticTexts
        let first = tiles.element(boundBy: straight.path.first!)
        let last = tiles.element(boundBy: straight.path.last!)
        XCTAssertEqual(first.label, ChainPuzzle.printed(puzzle.letters[straight.path.first!]))
        drag(from: first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
             to: last.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        wait(text("chain.foundCount"), label: "label == %@", "1 found")
        assertAppears(element("chain.tray.\(straight.word)"))
    }

    func testFinishShortOfPar() {
        openChain()
        let word = Oracle.chainWords[0]
        submit(word)
        wait(text("chain.foundCount"), label: "label == %@", "1 found")
        button("chain.finish").tap()

        assertAppears(text("complete.card"))
        XCTAssertEqual(text("complete.parBadge").label, "Short of par")
        let detail = text("complete.detail").label
        XCTAssertTrue(detail.hasSuffix("% of par · 1 words"), "detail '\(detail)'")
        XCTAssertNotNil(text("complete.time").label.range(of: Self.timePattern, options: .regularExpression))
        XCTAssertEqual(button("complete.define").label, "Define \(word.uppercased())")
        // The board stops scoring once finished.
        XCTAssertFalse(button("game.pause").exists)
        XCTAssertFalse(button("game.hint").exists)
    }

    func testKeepPlayingLoadsFreeBoardAndDoorTurnsEndless() {
        openChain()
        submit(Oracle.chainWords[0])
        wait(text("chain.foundCount"), label: "label == %@", "1 found")
        button("chain.finish").tap()
        assertAppears(button("complete.continue"))
        XCTAssertEqual(button("complete.continue").label, "Keep playing")
        button("complete.continue").tap()

        waitGone(text("complete.card"), timeout: 20)
        wait(text("chain.foundCount"), label: "label == %@", "0 found", timeout: 20)
        XCTAssertEqual(text("chain.score").label, "0")
        XCTAssertTrue(button("chain.finish").isEnabled)

        goHome()
        let door = button("home.mode.chain")
        wait(door, label: "label CONTAINS %@", "Daily solved")
        // The solved door routes to the endless board, not back to the finished daily.
        open(.chain)
        XCTAssertEqual(text("chain.foundCount").label, "0 found")
        XCTAssertFalse(text("complete.card").exists)
    }
}
