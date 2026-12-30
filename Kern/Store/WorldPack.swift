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
//  Owner rule (2026-12-30): the app is free; anyone who PAID for it up front
//  ($4.99), on any build, gets every world unlocked automatically. Paid buyers
//  are recognised by the version of the app they first downloaded.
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

/// What the App Store says about the first download of the app.
struct OriginalInstall: Sendable, Equatable {
    var version: String
    var isProduction: Bool
}

enum WorldAccess {
    static let bundleID = "com.blainemiller.Kern"

    /// The first build downloadable for free (1.3.0). Every build sold while
    /// Kern cost $4.99 is below it: 1...50 (Xcode Cloud's run counter restarted
    /// once, so numbers are 18...35, then 1...3, then 42...50). If another
    /// build is ever released while the app is still paid, raise this above it.
    /// `ci_scripts/ci_pre_xcodebuild.sh` refuses a lower cloud build number.
    static let firstFreeBuild = 51

    /// The same cutoff as a marketing version, for a first download on a Mac.
    static let firstFreeVersion = "1.3.0"

    /// Free forever: one calm, one warm, one green, so each mode has a home.
    static let freeWorlds: [WorldID] = [.ocean, .sunset, .forest]

    static func isFree(_ world: WorldID) -> Bool { freeWorlds.contains(world) }

    /// `originalAppVersion` is the CFBundleVersion of the first download on
    /// iOS and the CFBundleShortVersionString on macOS (this iPad app can be
    /// bought on a Mac), so a dotted value is read as a version and a bare
    /// number as a build. Sandbox, TestFlight and App Review report the
    /// placeholder "1.0", so only a production answer counts. Unknown or
    /// unparsable means not grandfathered.
    static func isGrandfathered(_ install: OriginalInstall?) -> Bool {
        guard let install, install.isProduction else { return false }
        let raw = install.version.trimmingCharacters(in: .whitespaces)
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.allSatisfy({ $0 != nil }) else { return false }
        let numbers = parts.compactMap { $0 }
        if numbers.count == 1 { return numbers[0] < firstFreeBuild }
        return numbers.lexicographicallyPrecedes(firstFreeVersion.split(separator: ".").compactMap { Int($0) })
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
