import Foundation
import KernCore
import Testing
@testable import Kern

/// Pins the code's Game Center identifiers to AppStore/gamecenter.json — the
/// file rocket pushes to App Store Connect. GameKit fails silently on unknown
/// ids, so drift between these two surfaces must be a test failure, never a
/// runtime mystery.
@Suite struct GameCenterIDTests {
    private func spec() throws -> (leaderboards: Set<String>, achievements: Set<String>) {
        let specURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // KernTests/
            .deletingLastPathComponent()   // repo root
            .appendingPathComponent("AppStore/gamecenter.json")
        let data = try Data(contentsOf: specURL)
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let boards = (json["leaderboards"] as! [[String: Any]]).map { $0["id"] as! String }
        let achievements = (json["achievements"] as! [[String: Any]]).map { $0["id"] as! String }
        return (Set(boards), Set(achievements))
    }

    @Test func everyCodeIdentifierExistsInTheSpec() throws {
        let spec = try spec()
        var codeBoards: Set<String> = [GameCenterID.dailyCombined, GameCenterID.alltimeEms]
        for mode in GameMode.allCases { codeBoards.insert(GameCenterID.daily(mode)) }
        #expect(codeBoards.subtracting(spec.leaderboards).isEmpty,
                "leaderboards in code but not in gamecenter.json")
        let codeAchievements = Set(GameCenterID.Achievement.allCases.map(\.rawValue))
        #expect(codeAchievements.subtracting(spec.achievements).isEmpty,
                "achievements in code but not in gamecenter.json")
    }

    @Test func everySpecIdentifierExistsInCode() throws {
        let spec = try spec()
        var codeBoards: Set<String> = [GameCenterID.dailyCombined, GameCenterID.alltimeEms]
        for mode in GameMode.allCases { codeBoards.insert(GameCenterID.daily(mode)) }
        #expect(spec.leaderboards.subtracting(codeBoards).isEmpty,
                "leaderboards in gamecenter.json with no code mapping")
        let codeAchievements = Set(GameCenterID.Achievement.allCases.map(\.rawValue))
        #expect(spec.achievements.subtracting(codeAchievements).isEmpty,
                "achievements in gamecenter.json with no code mapping")
    }

    @Test func everyEvergreenWorldHasAResonanceAchievement() {
        for world in WorldID.allCases where !world.isSeasonal {
            #expect(GameCenterID.resonanceAchievement(for: world) != nil,
                    "\(world.rawValue) has no resonance achievement")
        }
    }
}
