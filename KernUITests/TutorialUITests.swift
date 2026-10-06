import KernCore
import XCTest

/// First-run tutorial cards, one per mode: shown once, dismissed by "Show me",
/// never again after that.
final class TutorialUITests: KernUITestCase {
    private func checkTutorial(_ mode: GameMode, headline: String) {
        launch(tutorialsSeen: false)
        open(mode)
        let title = text("tutorial.headline")
        assertAppears(title)
        XCTAssertEqual(title.label, headline)
        XCTAssertFalse(text("tutorial.card").label.isEmpty, "tutorial detail line missing")
        button("tutorial.dismiss").tap()
        waitGone(title)
        XCTAssertTrue(boardMarker(mode).isHittable, "board not usable after dismissing the tutorial")

        // Seen means seen: leaving and coming back does not bring it back.
        goHome()
        open(mode)
        XCTAssertFalse(text("tutorial.headline").exists, "tutorial came back after Show me")
    }

    func testChainTutorial() {
        checkTutorial(.chain, headline: "Drag through neighbors")
    }

    func testWheelTutorial() {
        checkTutorial(.wheel, headline: "Swipe the wheel")
    }

    func testSearchTutorial() {
        checkTutorial(.search, headline: "Sweep a straight line")
    }
}
