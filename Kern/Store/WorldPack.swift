//
//  WorldPack.swift
//  Kern
//
//  Kern's optional world packs. A world is scenery plus music: it never
//  changes a word, a rule, a score or the daily board, so nothing paid can
//  help anyone win. Three evergreen worlds and every game mode stay free;
//  the other fifteen worlds come in five themed packs ($1.99 each, one-time,
//  non-consumable). Every player may also claim ONE pack free, of their
//  choice, once. The Player Won subscription unlocks all of them while it
//  lasts.
//
//  Owner rule (2026-12-10): anyone who PAID for the app up front ($4.99)
//  keeps every world that is live today; only genuinely new things cost money.
//  Paid buyers are recognised by the build they first installed.
//

import Foundation
import KernCore

enum WorldPack: String, CaseIterable, Identifiable, Sendable, Codable {
    case openAir = "openair"
    case study
    case fall
    case winter
    case brightDays = "brightdays"

    var id: String { rawValue }

    /// App Store product id (non-consumable, $1.99).
    var productID: String { "\(WorldAccess.bundleID).pack.\(rawValue)" }

    static func pack(forProductID id: String) -> WorldPack? { allCases.first { $0.productID == id } }

    /// The worlds the pack adds, in display order.
    var worlds: [WorldID] {
        switch self {
        case .openAir: [.desert, .river, .park]
        case .study: [.library, .printshop]
        case .fall: [.autumn, .halloween, .harvest]
        case .winter: [.snowfall, .winter, .midnight]
        case .brightDays: [.spring, .easter, .summer, .fourthofjuly]
        }
    }

    var displayName: String {
        switch self {
        case .openAir: String(localized: "Open Air")
        case .study: String(localized: "The Study")
        case .fall: String(localized: "Fall")
        case .winter: String(localized: "Winter")
        case .brightDays: String(localized: "Bright Days")
        }
    }

    var symbol: String {
        switch self {
        case .openAir: "leaf"
        case .study: "books.vertical"
        case .fall: "wind"
        case .winter: "snowflake"
        case .brightDays: "sun.max"
        }
    }

    /// The pack a world belongs to, or nil for a free world.
    static func pack(containing world: WorldID) -> WorldPack? { allCases.first { $0.worlds.contains(world) } }
}

// MARK: - Pure rules (unit-tested)

enum WorldAccess {
    static let bundleID = "com.blainemiller.Kern"

    /// The first build that sells world packs. Anyone whose original install
    /// was an earlier build paid up front and keeps every world. Set to the
    /// highest build already in App Store Connect + 1. Build numbers here are
    /// set by hand in project.yml and were not monotonic (30-35, then 1-3), so
    /// the packs release jumps to 100, above every paid-era build, and every
    /// later build must stay at or above it.
    static let firstPaidBuild = 100

    /// Free forever: one calm, one warm, one green, so each mode has a home.
    static let freeWorlds: [WorldID] = [.ocean, .sunset, .forest]

    static func isFree(_ world: WorldID) -> Bool { freeWorlds.contains(world) }

    /// `AppTransaction.originalAppVersion` is the CFBundleVersion of the first
    /// install on iOS. Unknown or unparsable means not grandfathered.
    static func isGrandfathered(originalAppVersion: String?, firstPaidBuild: Int = firstPaidBuild) -> Bool {
        guard let raw = originalAppVersion,
              let build = Int(raw.trimmingCharacters(in: .whitespaces)) else { return false }
        return build < firstPaidBuild
    }

    /// `everything`: grandfathered, or covered by Player Won. `packs`: bought or claimed.
    static func isUnlocked(_ world: WorldID, packs: Set<WorldPack>, everything: Bool) -> Bool {
        if everything || isFree(world) { return true }
        guard let pack = WorldPack.pack(containing: world) else { return true }
        return packs.contains(pack)
    }

    /// The world to actually show for a saved choice. A saved paid world
    /// (refund, lapsed subscription, entitlement not yet confirmed) falls back
    /// without overwriting the saved choice.
    static func effective(_ world: WorldID, fallback: WorldID = .ocean, unlocked: (WorldID) -> Bool) -> WorldID {
        unlocked(world) ? world : fallback
    }
}
