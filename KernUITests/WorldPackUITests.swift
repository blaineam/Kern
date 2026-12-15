import XCTest

/// World packs. UI-test mode has no App Store, so it runs fully unlocked; the
/// free-app tests pass `-KernUITestFree 1` to see what a new download sees.
final class WorldPackUITests: KernUITestCase {
    func testUnlockedAppPicksAnyWorldWithoutThePaywall() {
        launch()
        button("home.world.desert").tap()
        XCTAssertTrue(button("home.world.desert").isSelected)
        XCTAssertFalse(text("packs.title").exists)
    }

    func testFreeAppSendsALockedWorldToThePackSheet() {
        launch(extra: ["-KernUITestFree", "1"])
        // The free three pick normally.
        button("home.world.forest").tap()
        XCTAssertTrue(button("home.world.forest").isSelected)
        // A paid world opens the sheet instead of selecting.
        button("home.world.desert").tap()
        XCTAssertTrue(text("packs.title").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["SuiteSupportNote"].exists || element("SuiteSupportNote").exists,
                      "every paywall carries the optional-support note")
        XCTAssertTrue(button("packs.restore").exists)
        XCTAssertTrue(element("packs.terms").exists && element("packs.privacy").exists,
                      "subscriptions require Terms of Use and Privacy Policy links in the app")
        XCTAssertTrue(button("packs.claim.openair").exists, "the one free pick is offered on every pack")
        button("packs.done").tap()
        XCTAssertFalse(button("home.world.desert").isSelected)
        XCTAssertTrue(button("home.world.forest").isSelected, "the free pick of world must stay put")
    }

    func testTheFreePickUnlocksOnePackAndTheWorldsInIt() {
        launch(extra: ["-KernUITestFree", "1"])
        // A locked world opens the sheet (the capsule can sit off screen in the picker row).
        button("home.world.desert").tap()
        XCTAssertTrue(text("packs.title").waitForExistence(timeout: 5))
        button("packs.claim.openair").tap()
        XCTAssertTrue(element("packs.claimed.openair").waitForExistence(timeout: 5))
        XCTAssertFalse(button("packs.claim.study").exists, "the free pick is spent")
        button("packs.done").tap()
        // Desert is in the claimed pack, so it selects instead of opening the sheet.
        button("home.world.desert").tap()
        XCTAssertTrue(button("home.world.desert").isSelected, "a world in the claimed pack plays")
        XCTAssertFalse(text("packs.title").exists)
    }
}
