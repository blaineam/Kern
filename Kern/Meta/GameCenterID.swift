import KernCore

/// Identifiers come out of exhaustive switches over the model's own enums:
/// adding a mode or a world without giving it an identifier is a COMPILE
/// error, not a runtime no-op. That matters because GameKit fails silently
/// when asked to report an identifier the account doesn't know — no throw,
/// no callback, just nothing. Pinned to AppStore/gamecenter.json by test.
enum GameCenterID {
    static let dailyCombined = "kern.daily.combined"
    static let alltimeEms = "kern.alltime.ems"

    static func daily(_ mode: GameMode) -> String {
        switch mode {
        case .wheel: "kern.daily.wheel"
        case .search: "kern.daily.search"
        case .chain: "kern.daily.chain"
        }
    }

    enum Achievement: String, CaseIterable {
        case keming = "kern.achievement.keming"
        case firstLigature = "kern.achievement.first_ligature"
        case emDash = "kern.achievement.em_dash"
        case fullBleed = "kern.achievement.full_bleed"
        case fontOfKnowledge = "kern.achievement.font_of_knowledge"
        case leading = "kern.achievement.leading"
        case deepCurrent = "kern.achievement.deep_current"
        case oldGrowth = "kern.achievement.old_growth"
        case goldenHour = "kern.achievement.golden_hour"
        case duneWalker = "kern.achievement.dune_walker"
        case cardCatalog = "kern.achievement.card_catalog"
        case perennial = "kern.achievement.perennial"
        case meander = "kern.achievement.meander"
        case galleyProof = "kern.achievement.galley_proof"
    }

    /// The per-world resonance collection achievements. Seasonal worlds
    /// deliberately have none (a window-limited grind is a bad grind).
    static func resonanceAchievement(for world: WorldID) -> Achievement? {
        switch world {
        case .ocean: .deepCurrent
        case .forest: .oldGrowth
        case .sunset: .goldenHour
        case .desert: .duneWalker
        case .library: .cardCatalog
        case .park: .perennial
        case .river: .meander
        case .printshop: .galleyProof
        case .autumn, .halloween, .harvest, .snowfall, .midnight,
             .winter, .spring, .easter, .summer, .fourthofjuly: nil
        }
    }
}
