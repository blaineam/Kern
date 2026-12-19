import XCTest

/// App Review screenshot of the Ultimate Lifetime purchase (attached to the in-app purchase in App Store Connect).
/// Runs against the local StoreKit configuration (`Kern.storekit`), which is what the KernUI scheme loads.
final class ReviewShotUITests: KernUITestCase {
    func testLifetimeReviewScreenshot() {
        launch(extra: ["-KernUITestFree", "1"])
        button("home.world.desert").tap()
        XCTAssertTrue(text("packs.title").waitForExistence(timeout: 10))
        let card = element("packs.lifetime.com.blainemiller.Kern.suite.ultimate.lifetime")
        for _ in 0..<8 where !(card.exists && card.isHittable) { app.swipeUp() }
        XCTAssertTrue(card.waitForExistence(timeout: 20), "the lifetime card must load from the StoreKit configuration")
        XCTAssertTrue(button("packs.redeem").exists || element("packs.redeem").exists)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "review-lifetime"; a.lifetime = .keepAlways; add(a)
    }
}
