import GameKit
import SwiftUI

/// The slice of GameKit the service talks to. Production uses
/// `LiveGameCenterPlayer`; tests substitute a recorder so no sign-in sheet,
/// score or banner ever reaches the real Game Center.
@MainActor
protocol GameCenterPlayer: AnyObject {
    var isAuthenticated: Bool { get }
    func setAuthenticateHandler(_ handler: @escaping @MainActor (UIViewController?, Error?) -> Void)
    func disableAccessPoint()
    func submit(score: Int, leaderboardID: String) async throws
    func report(achievementID: String) async throws
}

@MainActor
final class LiveGameCenterPlayer: GameCenterPlayer {
    var isAuthenticated: Bool { GKLocalPlayer.local.isAuthenticated }

    func setAuthenticateHandler(_ handler: @escaping @MainActor (UIViewController?, Error?) -> Void) {
        GKLocalPlayer.local.authenticateHandler = { viewController, error in
            // GameKit documents the handler as main-thread.
            MainActor.assumeIsolated { handler(viewController, error) }
        }
    }

    func disableAccessPoint() { GKAccessPoint.shared.isActive = false }

    func submit(score: Int, leaderboardID: String) async throws {
        try await GKLeaderboard.submitScore(
            score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [leaderboardID])
    }

    func report(achievementID: String) async throws {
        let achievement = GKAchievement(identifier: achievementID)
        achievement.percentComplete = 100
        achievement.showsCompletionBanner = true
        try await GKAchievement.report([achievement])
    }
}

/// Game Center is a mirror, never the source of truth: local persistence owns
/// all progress, and a player who declines GC loses only online standings.
@MainActor
@Observable
final class GameCenterService {
    static let shared = GameCenterService()

    private(set) var isAuthenticated = false
    @ObservationIgnored private let player: GameCenterPlayer
    @ObservationIgnored private let presenter: @MainActor (UIViewController) -> Void

    init(
        player: GameCenterPlayer = LiveGameCenterPlayer(),
        presenter: @escaping @MainActor (UIViewController) -> Void = GameCenterService.present
    ) {
        self.player = player
        self.presenter = presenter
    }

    func authenticate() async {
        #if DEBUG
        if UITestMode.isActive { return }
        #endif
        player.setAuthenticateHandler { [weak self] viewController, error in
            guard let self else { return }
            if let viewController {
                self.presenter(viewController)
                return
            }
            if error != nil {
                self.isAuthenticated = false
                return
            }
            self.isAuthenticated = self.player.isAuthenticated
            // Kern draws its own leaderboard surfaces; the floating access
            // point would fight the world scenes.
            self.player.disableAccessPoint()
        }
    }

    func submit(score: Int, leaderboardID: String) async {
        guard isAuthenticated else { return }
        try? await player.submit(score: score, leaderboardID: leaderboardID)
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
        Task { try? await player.report(achievementID: id) }
    }

    static func present(_ viewController: UIViewController) {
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
