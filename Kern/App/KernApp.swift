import MillerKit
import SwiftUI

@main
struct KernApp: App {
    // .game gates are looser than .utility (5 launches / 2 days / 5 wins).
    @StateObject private var rating = RatingManager(gates: .game)
    @Environment(\.scenePhase) private var scenePhase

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
                    startPacks()
                    rating.recordLaunch()
                    await GameCenterService.shared.authenticate()
                }
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    Task {
                        await WorldPackStore.shared.refresh()
                        await PlayerWonAccess.shared.refresh()
                        WorldPackStore.shared.refreshClaim()
                    }
                }
        }
    }

    /// Player Won plugs into the pack store through the entitlement seam; the
    /// store re-reads its bundles whenever the subscription answer changes.
    @MainActor private func startPacks() {
        let store = WorldPackStore.shared
        let playerWon = PlayerWonAccess.shared
        store.bundles = [playerWon.entitlement]
        playerWon.onChange = { store.reevaluateBundles() }
        store.start()
        playerWon.start()
    }
}
