//
//  WorldPack.swift
//  Kern
//
//  Kern's optional world packs. A world is scenery plus music: it never
//  changes a word, a rule, a score or the daily board, so nothing paid can
//  help anyone win. Three evergreen worlds and every game mode stay free;
//  the other fifteen worlds come in five themed packs ($1.99 each, one-time,
//  non-consumable). Every player may also claim ONE pack free, of their
//  choice, once. "Every World" ($5.99, one-time) unlocks all of them and any
//  world added later (owner, 2026-12-31). The Player Won subscription unlocks
//  all of them while it lasts.
//
//  Owner rule (2026-12-30): the app is free; anyone who PAID for it up front
//  ($4.99), on any build, gets every world unlocked automatically. Paid buyers
//  are recognised by the version of the app they first downloaded.
//

import Foundation
import KernCore
import MillerSuite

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

/// What the App Store says about the first download of the app.
struct OriginalInstall: Sendable, Equatable {
    var version: String
    var isProduction: Bool
    var date: Date? = nil
}

enum WorldAccess {
    static let bundleID = "com.blainemiller.Kern"

    /// "Every World": one non-consumable for every pack and every world added later ($5.99). Kern only.
    static let everyWorldProductID = "\(bundleID).allworlds"

    /// Everything Kern itself sells: the unlock, then the packs.
    static let ownProductIDs = [everyWorldProductID] + WorldPack.allCases.map(\.productID)

    /// The first build downloadable for free (1.3.0). Every build sold while
    /// Kern cost $4.99 is below it: 1...50 (Xcode Cloud's run counter restarted
    /// once, so numbers are 18...35, then 1...3, then 42...50). If another
    /// build is ever released while the app is still paid, raise this above it.
    /// `ci_scripts/ci_pre_xcodebuild.sh` refuses a lower cloud build number.
    static let firstFreeBuild = 51

    /// The same cutoff as a marketing version, for a first download on a Mac.
    static let firstFreeVersion = "1.3.0"

    /// A purchase before this moment counts too, whatever version it records. Never later than the moment the
    /// download became free.
    static let freeSince = Date(timeIntervalSince1970: 1_798_675_200) // 2026-12-31 00:00 UTC

    static let cutoff = SuiteGrandfather.Cutoff(firstFreeBuild: firstFreeBuild, firstFreeMacVersion: firstFreeVersion, freeSince: freeSince)

    /// Free forever: one calm, one warm, one green, so each mode has a home.
    static let freeWorlds: [WorldID] = [.ocean, .sunset, .forest]

    static func isFree(_ world: WorldID) -> Bool { freeWorlds.contains(world) }

    /// Whether this download was paid for: by its first build (a Mac purchase records the marketing version) or by
    /// its purchase date. Sandbox, TestFlight and App Review never count, so they see the pack store.
    static func isGrandfathered(_ install: OriginalInstall?) -> Bool {
        guard let install else { return false }
        // A version with a missing part ("1.") is unreadable and proves nothing; the purchase date still can.
        let parts = install.version.trimmingCharacters(in: .whitespaces).split(separator: ".", omittingEmptySubsequences: false)
        let version = parts.contains("") ? nil : install.version
        return SuiteGrandfather.isGrandfathered(originalAppVersion: version, originalPurchaseDate: install.date,
                                                environment: install.isProduction ? .production : .sandbox, cutoff: cutoff)
    }

    /// `everything`: grandfathered, Every World, or covered by Player Won. `packs`: bought or claimed.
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
