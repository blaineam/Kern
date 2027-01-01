import XCTest

/// World packs. UI-test mode has no App Store, so it runs fully unlocked; the
/// free-app tests pass `-KernUITestFree 1` to see what a new download sees.
final class WorldPackUITests: KernUITestCase {
    private func pack(_ name: String) -> String { "com.blainemiller.Kern.pack.\(name)" }

    /// Scrolls the paywall until the element sits clear of the buy panel.
    private func reveal(_ e: XCUIElement) {
        // Drag inside the sheet: on iPad a swipe on the whole app can miss the form sheet.
        let page = app.scrollViews["SuiteShowcasePage"].firstMatch
        for _ in 0..<14 {
            if e.exists && e.isHittable && !underPanel(e) { return }
            guard page.exists else { app.swipeUp(velocity: .slow); continue }
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)),
                       withVelocity: .slow, thenHoldForDuration: 0.1)
        }
    }

    /// `isHittable` is also true for a card behind the buy panel, where a tap lands on a buy button.
    private func underPanel(_ e: XCUIElement) -> Bool {
        let panel = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'SuiteOffer.' OR identifier == 'SuiteShowcaseBuy'"))
            .allElementsBoundByIndex.map(\.frame)
        guard let top = panel.map(\.minY).min(), let left = panel.map(\.minX).min() else { return false }
        return e.frame.midX >= left && e.frame.midY >= top - 24
    }

    func testUnlockedAppPicksAnyWorldWithoutThePaywall() {
        launch()
        button("home.world.desert").tap()
        XCTAssertTrue(button("home.world.desert").isSelected)
        XCTAssertFalse(element("SuiteShowcaseHeadline").exists)
    }

    func testFreeAppSendsALockedWorldToThePackSheet() {
        launch(extra: ["-KernUITestFree", "1"])
        // The free three pick normally.
        button("home.world.forest").tap()
        XCTAssertTrue(button("home.world.forest").isSelected)
        // A paid world opens the sheet, on its own pack, instead of selecting.
        button("home.world.desert").tap()
        XCTAssertTrue(element("SuiteShowcaseHeadline").waitForExistence(timeout: 5))
        XCTAssertTrue(element("SuiteOffer.\(pack("openair"))").waitForExistence(timeout: 10))
        XCTAssertTrue(element("SuiteOffer.\(pack("openair"))").isSelected)
        XCTAssertTrue(element("SuiteShowcaseRestore").exists)
        XCTAssertTrue(element("SuiteShowcaseTerms").exists && element("SuiteShowcasePrivacy").exists,
                      "subscriptions require Terms of Use and Privacy Policy links in the app")
        XCTAssertTrue(element("SuiteShowcaseFreePick").exists, "the one free pick is offered")
        // It is offered on whichever pack is selected.
        let study = element("SuitePack.\(pack("study"))")
        reveal(study)
        study.tap()
        XCTAssertTrue(element("SuiteOffer.\(pack("study"))").waitForExistence(timeout: 5))
        XCTAssertTrue(element("SuiteShowcaseFreePick").exists)
        reveal(element("SuiteSupportNote"))
        XCTAssertTrue(element("SuiteSupportNote").exists, "every paywall carries the optional-support note")
        button("SuiteShowcaseClose").tap()
        XCTAssertFalse(button("home.world.desert").isSelected)
        XCTAssertTrue(button("home.world.forest").isSelected, "the free pick of world must stay put")
    }

    func testEveryWorldIsTheFirstCardAndCanBeChosen() {
        launch(extra: ["-KernUITestFree", "1"])
        button("home.world.desert").tap()
        let tile = element("SuiteOffer.com.blainemiller.Kern.allworlds")
        XCTAssertTrue(tile.waitForExistence(timeout: 10), "the one-time unlock is in the buy panel")
        XCTAssertTrue(tile.label.contains("5.99"), tile.label)
        XCTAssertFalse(tile.isSelected, "the pack behind the tapped world is selected first")
        tile.tap()
        XCTAssertTrue(tile.isSelected)
        XCTAssertFalse(element("SuiteShowcaseFreePick").exists, "the free pick is for a pack")
        XCTAssertTrue(element("SuiteRenewalLine").exists, "the terms stay beside the button")
        button("SuiteShowcaseClose").tap()
    }

    func testTheFreePickUnlocksOnePackAndTheWorldsInIt() {
        launch(extra: ["-KernUITestFree", "1"])
        // A locked world opens the sheet (the capsule can sit off screen in the picker row).
        button("home.world.desert").tap()
        XCTAssertTrue(element("SuiteShowcaseHeadline").waitForExistence(timeout: 5))
        XCTAssertTrue(element("SuiteShowcaseFreePick").waitForExistence(timeout: 10))
        element("SuiteShowcaseFreePick").tap()
        XCTAssertTrue(button("SuiteShowcaseFreePickConfirm").waitForExistence(timeout: 5))
        button("SuiteShowcaseFreePickConfirm").tap()
        waitGone(element("SuiteShowcaseFreePickNote"))
        let openAir = element("SuitePack.\(pack("openair"))")
        reveal(openAir)
        XCTAssertTrue(openAir.label.contains("Yours"), openAir.label)
        XCTAssertFalse(openAir.isEnabled)
        XCTAssertFalse(element("SuiteShowcaseFreePick").exists, "the free pick is spent")
        button("SuiteShowcaseClose").tap()
        // Desert is in the claimed pack, so it selects instead of opening the sheet.
        button("home.world.desert").tap()
        XCTAssertTrue(button("home.world.desert").isSelected, "a world in the claimed pack plays")
        XCTAssertFalse(element("SuiteShowcaseHeadline").exists)
    }
}
