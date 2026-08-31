import KernCore
import MillerKit
import Testing
@testable import Kern

@Suite @MainActor struct AppSmokeTests {
    @Test func everyWorldHasASpec() {
        for id in WorldID.allCases {
            #expect(WorldCatalog.world(for: id).id == id, "missing World spec for \(id.rawValue)")
        }
        #expect(WorldCatalog.all.count == WorldID.allCases.count)
    }

    @Test func screenshotModeReadsLaunchArgument() {
        // Not launched with the flag in a unit-test host.
        #expect(ScreenshotMode.scene == nil)
        #expect(!ScreenshotMode.isActive)
    }

    @Test func suiteAppIdentity() {
        #expect(SuiteApp.kern.name == "Kern")
        #expect(SuiteApp.kern.supportURL == nil, "paid game must not carry a funding link")
    }
}
