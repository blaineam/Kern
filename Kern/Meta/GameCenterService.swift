import GameKit
import SwiftUI

/// Game Center is a mirror, never the source of truth: local persistence owns
/// all progress, and a player who declines GC loses only online standings.
@MainActor
@Observable
final class GameCenterService {
    static let shared = GameCenterService()

    private(set) var isAuthenticated = false

    func authenticate() async {
        #if DEBUG
        if UITestMode.isActive { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, error in
            guard let self else { return }
            if let viewController {
                Self.present(viewController)
                return
            }
            if error != nil {
                self.isAuthenticated = false
                return
            }
            self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
            // Kern draws its own leaderboard surfaces; the floating access
            // point would fight the world scenes.
            GKAccessPoint.shared.isActive = false
        }
    }

    func submit(score: Int, leaderboardID: String) async {
        guard isAuthenticated else { return }
        try? await GKLeaderboard.submitScore(
            score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [leaderboardID])
    }

    /// The system Game Center surfaces — presentation and dismissal are the
    /// OS's problem. If the player never signed in, trigger raises the
    /// sign-in flow first.
    func showLeaderboards() {
        #if DEBUG
        if UITestMode.isActive {
            UITestProbe.shared.lastGameCenterRequest = "leaderboards"
            return
        }
        #endif
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }

    func showAchievements() {
        #if DEBUG
        if UITestMode.isActive {
            UITestProbe.shared.lastGameCenterRequest = "achievements"
            return
        }
        #endif
        GKAccessPoint.shared.trigger(state: .achievements) {}
    }

    func report(achievement id: String) {
        guard isAuthenticated else { return }
        let achievement = GKAchievement(identifier: id)
        achievement.percentComplete = 100
        achievement.showsCompletionBanner = true
        Task { try? await GKAchievement.report([achievement]) }
    }

    private static func present(_ viewController: UIViewController) {
        guard
            let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).first,
            let root = scene.keyWindow?.rootViewController
        else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        top.present(viewController, animated: true)
    }
}
