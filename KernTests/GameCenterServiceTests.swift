import Foundation
import Testing
import UIKit
@testable import Kern

/// Stands in for GameKit: records what the service asked for and lets a test
/// play the system's part (signing in, failing, presenting a sheet).
@MainActor
final class FakeGameCenterPlayer: GameCenterPlayer {
    struct Boom: Error {}

    var isAuthenticated = false
    private(set) var handler: (@MainActor (UIViewController?, Error?) -> Void)?
    private(set) var accessPointDisabledCount = 0
    private(set) var submissions: [(score: Int, leaderboard: String)] = []
    private(set) var reports: [String] = []
    var failing = false

    func setAuthenticateHandler(_ handler: @escaping @MainActor (UIViewController?, Error?) -> Void) {
        self.handler = handler
    }

    func disableAccessPoint() { accessPointDisabledCount += 1 }

    func submit(score: Int, leaderboardID: String) async throws {
        submissions.append((score, leaderboardID))
        if failing { throw Boom() }
    }

    func report(achievementID: String) async throws {
        reports.append(achievementID)
        if failing { throw Boom() }
    }
}

@Suite @MainActor struct GameCenterServiceTests {
    private let player = FakeGameCenterPlayer()
    private let box = PresentedBox()

    final class PresentedBox { var controllers: [UIViewController] = [] }

    /// Plays the system: calls the sign-in handler the service installed.
    private func fire(_ controller: UIViewController?, _ error: Error?) throws {
        let handler = try #require(player.handler)
        handler(controller, error)
    }

    private func makeService() -> GameCenterService {
        let box = self.box
        return GameCenterService(player: player, presenter: { box.controllers.append($0) })
    }

    @Test func nothingIsSentBeforeSignIn() async {
        let service = makeService()
        #expect(!service.isAuthenticated)
        await service.submit(score: 1_234, leaderboardID: "kern.board")
        service.report(achievement: "kern.ach")
        for _ in 0..<30 { await Task.yield() }
        #expect(player.submissions.isEmpty, "a declined sign-in loses only online standings")
        #expect(player.reports.isEmpty)
    }

    @Test func authenticatingInstallsTheHandlerOnce() async {
        let service = makeService()
        await service.authenticate()
        #expect(player.handler != nil)
        #expect(!service.isAuthenticated, "signing in is the system's call, not ours")
    }

    @Test func aSuccessfulSignInMirrorsTheStateAndHidesTheAccessPoint() async throws {
        let service = makeService()
        await service.authenticate()
        player.isAuthenticated = true
        try fire(nil, nil)
        #expect(service.isAuthenticated)
        #expect(player.accessPointDisabledCount == 1, "Kern draws its own surfaces")
    }

    @Test func aSignInThatEndsUnauthenticatedStaysOff() async throws {
        let service = makeService()
        await service.authenticate()
        player.isAuthenticated = false
        try fire(nil, nil)
        #expect(!service.isAuthenticated)
    }

    @Test func anErrorSignsTheServiceOut() async throws {
        let service = makeService()
        await service.authenticate()
        player.isAuthenticated = true
        try fire(nil, nil)
        #expect(service.isAuthenticated)
        try fire(nil, FakeGameCenterPlayer.Boom())
        #expect(!service.isAuthenticated)
    }

    @Test func theSystemSignInSheetIsHandedToThePresenter() async throws {
        let service = makeService()
        await service.authenticate()
        let sheet = UIViewController()
        try fire(sheet, nil)
        #expect(box.controllers == [sheet])
        #expect(!service.isAuthenticated, "presenting is not signing in")
        #expect(player.accessPointDisabledCount == 0)
    }

    @Test func signedInScoresAndAchievementsReachGameCenter() async throws {
        let service = makeService()
        await service.authenticate()
        player.isAuthenticated = true
        try fire(nil, nil)

        await service.submit(score: 9_000, leaderboardID: "kern.daily.wheel")
        #expect(player.submissions.count == 1)
        #expect(player.submissions.first?.score == 9_000)
        #expect(player.submissions.first?.leaderboard == "kern.daily.wheel")

        service.report(achievement: "kern.first")
        for _ in 0..<200 where player.reports.isEmpty { await Task.yield() }
        #expect(player.reports == ["kern.first"])
    }

    @Test func gameCenterFailuresAreSwallowedNeverSurfacedToPlay() async throws {
        let service = makeService()
        await service.authenticate()
        player.isAuthenticated = true
        try fire(nil, nil)
        player.failing = true
        await service.submit(score: 5, leaderboardID: "kern.board")
        service.report(achievement: "kern.ach")
        for _ in 0..<200 where player.reports.isEmpty { await Task.yield() }
        #expect(player.submissions.count == 1 && player.reports.count == 1, "attempted, then dropped quietly")
        #expect(service.isAuthenticated)
    }

    @Test func aServiceThatWentAwayIgnoresALateCallback() async throws {
        var service: GameCenterService? = makeService()
        await service?.authenticate()
        let handler = try #require(player.handler)
        service = nil
        player.isAuthenticated = true
        handler(nil, nil)
        #expect(player.accessPointDisabledCount == 0, "a released service must not be touched")
    }
}
