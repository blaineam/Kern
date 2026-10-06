import XCTest

/// The settings sheet: audio toggles (seeded off in test mode), tutorial
/// replay, and the MillerKit About section. External links are never tapped.
final class SettingsUITests: KernUITestCase {
    private func openSettings() {
        button("home.settings").tap()
        assertAppears(app.navigationBars["Settings"])
    }

    private func toggle(_ id: String) -> XCUIElement {
        app.switches.matching(identifier: id).firstMatch
    }

    /// Tap the switch knob itself, not the row's label.
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    func testSettingsTogglesPersist() {
        launch()
        openSettings()
        let music = toggle("settings.music")
        let sfx = toggle("settings.sfx")
        assertAppears(music)
        XCTAssertEqual(music.value as? String, "0", "music is seeded off in test mode")
        XCTAssertEqual(sfx.value as? String, "0", "sound effects are seeded off in test mode")

        flip(music)
        wait(music, label: "value == %@", "1")
        XCTAssertEqual(sfx.value as? String, "0", "flipping music touched sound effects")

        button("settings.done").tap()
        waitGone(app.navigationBars["Settings"])

        openSettings()
        XCTAssertEqual(toggle("settings.music").value as? String, "1", "music setting not kept")
        XCTAssertEqual(toggle("settings.sfx").value as? String, "0")
        flip(toggle("settings.music"))
        wait(toggle("settings.music"), label: "value == %@", "0")
    }

    func testReplayTutorialBringsCardsBack() {
        launch(tutorialsSeen: true)
        open(.chain)
        XCTAssertFalse(element("tutorial.card").exists, "tutorial shown although marked seen")
        goHome()

        openSettings()
        button("settings.replayTutorial").tap()
        // Replaying dismisses the sheet.
        waitGone(app.navigationBars["Settings"])

        open(.chain)
        let headline = text("tutorial.headline")
        assertAppears(headline)
        XCTAssertEqual(headline.label, "Drag through neighbors")
    }

    func testAboutSectionShowsVersion() {
        launch()
        openSettings()
        let version = app.staticTexts["Version"]
        if !version.exists { app.swipeUp() }
        assertAppears(version)
        // The row carries a real version string next to it (never tapped: links leave the app).
        let row = app.cells.containing(.staticText, identifier: "Version").firstMatch
        let versionText = row.staticTexts.allElementsBoundByIndex.map(\.label).filter { $0 != "Version" }
        XCTAssertTrue(versionText.contains { $0.range(of: #"^\d+\.\d+"#, options: .regularExpression) != nil },
                      "no version number in \(versionText)")
        button("settings.done").tap()
        waitGone(app.navigationBars["Settings"])
    }

    func testScreenshotRouteOpensSettings() {
        // The capture rig's -KernLaunchRoute still lands on the settings sheet.
        launch(extra: ["-KernLaunchRoute", "settings"])
        assertAppears(app.navigationBars["Settings"])
        assertAppears(toggle("settings.music"))
    }
}
