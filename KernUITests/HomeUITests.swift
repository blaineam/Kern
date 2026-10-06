import XCTest

/// The home menu: wordmark, daily header, the three mode doors, the stubbed
/// Game Center capsules, and the world picker.
final class HomeUITests: KernUITestCase {
    func testHomeShowsThreeOpenDailies() {
        launch()
        XCTAssertEqual(text("home.wordmark").label, "Kern")
        XCTAssertTrue(text("home.dailyHeader").label.hasPrefix("Daily Kern — "),
                      "header was '\(text("home.dailyHeader").label)'")
        for (id, title) in [("wheel", "Wheel"), ("search", "Search"), ("chain", "Chain")] {
            let door = button("home.mode.\(id)")
            XCTAssertTrue(door.isHittable, "\(title) door not hittable")
            XCTAssertTrue(door.label.hasPrefix(title), "door label '\(door.label)'")
            // A wiped install has solved nothing: no badge, no ∞.
            XCTAssertFalse(door.label.contains("Daily solved"), "\(title) shows solved on a fresh install")
            XCTAssertFalse(element("home.mode.\(id).solvedBadge").exists)
        }
        XCTAssertTrue(button("home.leaderboards").isHittable)
        XCTAssertTrue(button("home.achievements").isHittable)
        XCTAssertTrue(button("home.settings").isHittable)
    }

    func testWorldPickerSelectsWorldAndRemembersIt() {
        launch()
        let shuffle = button("home.world.shuffle")
        let forest = button("home.world.forest")
        XCTAssertTrue(shuffle.isSelected, "Shuffle is the default experience")
        XCTAssertFalse(forest.isSelected)
        XCTAssertEqual(forest.label, "Forest")

        forest.tap()
        XCTAssertTrue(forest.isSelected)
        XCTAssertFalse(shuffle.isSelected)

        // The pick is stored (kern.world.selection) and survives a relaunch.
        app.terminate()
        launch(keepState: true)
        XCTAssertTrue(button("home.world.forest").isSelected, "picked world forgotten across launch")
        XCTAssertFalse(button("home.world.shuffle").isSelected)

        // Back to Shuffle.
        button("home.world.shuffle").tap()
        XCTAssertTrue(button("home.world.shuffle").isSelected)
        XCTAssertFalse(button("home.world.forest").isSelected)
    }

    func testGameCenterButtonsAreStubbed() {
        launch()
        let probe = text("uitest.gc")
        XCTAssertEqual(probe.label, "none")
        button("home.leaderboards").tap()
        wait(probe, label: "label == %@", "leaderboards")
        button("home.achievements").tap()
        wait(probe, label: "label == %@", "achievements")
        // No system Game Center sheet came up over the menu.
        XCTAssertTrue(button("home.mode.wheel").isHittable)
    }

    func testLandscapeHomeAndBoardLayout() throws {
        try XCTSkipUnless(isPad, "iPhone is portrait-only; landscape is an iPad layout")
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        // Let the rotation land before touching anything: a tap mid-rotation
        // is synthesized against the old frames and misses.
        let window = app.windows.firstMatch
        let landscape = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in window.frame.width > window.frame.height }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [landscape], timeout: 10), .completed, "never rotated")
        waitUntilSettled(button("home.mode.wheel"))
        for id in ["wheel", "search", "chain"] {
            XCTAssertTrue(button("home.mode.\(id)").isHittable, "\(id) door lost in landscape")
        }
        XCTAssertTrue(button("home.world.shuffle").isHittable, "world picker fell off in landscape")
        open(.wheel)
        let letters = element("wheel.letters")
        assertAppears(letters)
        XCTAssertTrue(letters.isHittable)
        XCTAssertGreaterThan(window.frame.width, window.frame.height)
    }
}
