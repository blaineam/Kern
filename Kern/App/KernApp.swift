import MillerKit
import SwiftUI

@main
struct KernApp: App {
    // .game gates are looser than .utility (5 launches / 2 days / 5 wins).
    @StateObject private var rating = RatingManager(gates: .game)

    #if DEBUG
    init() {
        // XCUITest harness: wipe/seed state before anything reads defaults.
        UITestMode.prepare()
    }
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(rating)
                .task {
                    rating.recordLaunch()
                    await GameCenterService.shared.authenticate()
                }
        }
    }
}
