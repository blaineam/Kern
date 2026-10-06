import KernCore
import XCTest

/// Pause hides the board and stops the clock; the menu exit keeps the session.
final class PauseUITests: KernUITestCase {
    func testPauseHidesBoardAndResumes() {
        launch()
        open(.search)
        let grid = app.staticTexts.matching(identifier: "search.grid").firstMatch
        XCTAssertTrue(grid.isHittable)

        button("game.pause").tap()
        assertAppears(text("pause.card"))
        XCTAssertEqual(text("pause.card").label, "Paused")
        let time = text("pause.time")
        XCTAssertNotNil(time.label.range(of: Self.timePattern, options: .regularExpression),
                        "pause time '\(time.label)' is not m:ss")
        // The board is gone, and so are the toolbar controls.
        XCTAssertFalse(grid.isHittable, "board still visible while paused")
        XCTAssertFalse(button("game.pause").exists)
        XCTAssertFalse(button("game.hint").exists, "a hint during a pause would be a free reveal")

        button("pause.resume").tap()
        waitGone(text("pause.card"))
        XCTAssertTrue(grid.isHittable)
        XCTAssertTrue(button("game.pause").exists)
        XCTAssertEqual(button("game.hint").label, "Hint, 3 remaining")
    }

    func testPauseExitReturnsHomeAndKeepsSession() {
        launch()
        open(.chain)
        let word = Oracle.chainWords[0]
        submit(word)
        wait(text("chain.foundCount"), label: "label == %@", "1 found")

        button("game.pause").tap()
        button("pause.exit").tap()
        assertAppears(button("home.mode.chain"))

        // Same session on return, still paused by hand until Resume.
        open(.chain)
        XCTAssertEqual(text("chain.foundCount").label, "1 found")
        if text("pause.card").exists {
            button("pause.resume").tap()
            waitGone(text("pause.card"))
        }
        assertAppears(element("chain.tray.\(word)"))
    }
}
