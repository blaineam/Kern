import KernCore
import XCTest

/// Mid-game dailies survive a relaunch (the kern.session.<mode> snapshot).
final class PersistenceUITests: KernUITestCase {
    func testDailyProgressSurvivesRelaunch() {
        launch()
        open(.chain)
        let word = Oracle.chainWords[0]
        submit(word)
        wait(text("chain.foundCount"), label: "label == %@", "1 found")
        let hint = button("game.hint")
        hint.tap()
        wait(hint, label: "label == %@", "Hint, 2 remaining")

        app.terminate()
        launch(keepState: true)
        open(.chain)
        XCTAssertEqual(text("chain.foundCount").label, "1 found", "daily progress lost on relaunch")
        XCTAssertEqual(text("chain.score").label, "\(Scoring.points(forLength: word.count))")
        XCTAssertEqual(button("game.hint").label, "Hint, 2 remaining", "spent hint came back on relaunch")
        assertAppears(element("chain.tray.\(word)"))
    }

    func testWipedLaunchStartsClean() {
        launch()
        open(.chain)
        submit(Oracle.chainWords[0])
        wait(text("chain.foundCount"), label: "label == %@", "1 found")
        app.terminate()
        // A normal test launch wipes state: nothing carries over between tests.
        launch()
        open(.chain)
        XCTAssertEqual(text("chain.foundCount").label, "0 found")
    }
}
