//
//  WorldPackStore.swift
//  Kern
//
//  Which worlds this player may use: the free three, packs they bought, the
//  one pack they claimed free, everything for paid-upfront buyers and for
//  owners of Every World, and everything while Player Won is active. Only the starter of a multiplayer
//  game is ever checked; an invited player joins and plays free.
//

import Foundation
import KernCore
import Observation
import StoreKit

// MARK: - Where entitlement facts come from (tests drive a fake)

protocol WorldPackEntitlementSource: Sendable {
    /// Nil when there is no verified answer.
    func originalInstall() async -> OriginalInstall?
    /// Product ids with a verified, unrevoked purchase.
    func purchasedProductIDs() async -> Set<String>
    /// Localised prices by product id, for `WorldAccess.ownProductIDs`.
    func prices() async -> [String: String]
    func purchase(_ productID: String) async throws -> Bool
    func sync() async
}

struct StoreKitWorldPackSource: WorldPackEntitlementSource {
    func originalInstall() async -> OriginalInstall? {
        guard case .verified(let tx)? = try? await AppTransaction.shared else { return nil }
        return OriginalInstall(version: tx.originalAppVersion, isProduction: tx.environment == .production,
                               date: tx.originalPurchaseDate)
    }

    func purchasedProductIDs() async -> Set<String> {
        var ids = Set<String>()
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result, tx.revocationDate == nil { ids.insert(tx.productID) }
        }
        return ids
    }

    func prices() async -> [String: String] {
        let products = (try? await Product.products(for: WorldAccess.ownProductIDs)) ?? []
        return Dictionary(products.map { ($0.id, $0.displayPrice) }, uniquingKeysWith: { first, _ in first })
    }

    func purchase(_ productID: String) async throws -> Bool {
        guard let product = try await Product.products(for: [productID]).first else { return false }
        switch try await product.purchase() {
        case .success(let result):
            if case .verified(let tx) = result { await tx.finish(); return true }
            return false
        default:
            return false
        }
    }

    func sync() async { try? await AppStore.sync() }
}

// MARK: - Store

@Observable
@MainActor
final class WorldPackStore {
    static let shared = WorldPackStore()

    /// Packs bought, plus the one claimed free.
    private(set) var ownedPacks: Set<WorldPack>
    /// The one free pack, once chosen.
    private(set) var claimedPack: WorldPack?
    /// Every World was bought: every pack, and any world added later.
    private(set) var ownsEveryWorld: Bool
    /// Grandfathered, an owner of Every World, or covered by a bundle (Player Won).
    private(set) var everythingUnlocked: Bool
    /// Localised prices by product id.
    private(set) var prices: [String: String] = [:]
    private(set) var isWorking = false
    var message: String?

    /// Additional entitlement sources (Player Won). Any active one unlocks every pack.
    var bundles: [any PackEntitlementSource] = [NoBundleEntitlement()] {
        didSet { applyBundles() }
    }

    @ObservationIgnored private var purchased: Set<WorldPack>
    private var grandfathered: Bool
    @ObservationIgnored private let source: WorldPackEntitlementSource
    @ObservationIgnored private let claimStore: FreePackClaim
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private static let purchasedKey = "kern.packs.purchased"
    @ObservationIgnored private static let everyWorldKey = "kern.everyworld.purchased"
    @ObservationIgnored private static let grandfatheredKey = "kern.packs.grandfathered"
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// The last verified answers are cached so the app starts unlocked offline;
    /// they are re-checked on every launch.
    init(source: WorldPackEntitlementSource = StoreKitWorldPackSource(),
         claim: FreePackClaim = FreePackClaim(),
         defaults: UserDefaults = .standard) {
        self.source = source
        self.claimStore = claim
        self.defaults = defaults
        let cached = Set((defaults.stringArray(forKey: Self.purchasedKey) ?? []).compactMap(WorldPack.init(rawValue:)))
        self.purchased = cached
        self.grandfathered = defaults.bool(forKey: Self.grandfatheredKey)
        let claimed = claim.current()
        self.claimedPack = claimed
        self.ownedPacks = cached.union(claimed.map { [$0] } ?? [])
        self.ownsEveryWorld = defaults.bool(forKey: Self.everyWorldKey)
        self.everythingUnlocked = defaults.bool(forKey: Self.grandfatheredKey) || defaults.bool(forKey: Self.everyWorldKey)
        #if DEBUG
        if Self.hermeticUnlocked { grandfathered = true; everythingUnlocked = true }
        #endif
    }

    #if DEBUG
    /// Hermetic UI-test mode has no App Store (and wipes defaults), so it runs
    /// fully unlocked unless the test passes `-KernUITestFree 1` to see the free app.
    static var hermeticUnlocked: Bool {
        guard UITestMode.isActive else { return false }
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-KernUITestFree"), i + 1 < args.count else { return true }
        return args[i + 1] != "1"
    }
    #endif

    // MARK: Queries

    func isUnlocked(_ world: WorldID) -> Bool {
        WorldAccess.isUnlocked(world, packs: ownedPacks, everything: everythingUnlocked)
    }

    func isUnlocked(_ pack: WorldPack) -> Bool { everythingUnlocked || ownedPacks.contains(pack) }

    /// The worlds this player can use today (evergreen always, seasonal in season).
    func usableWorlds(on day: Date = .now) -> [WorldID] {
        WorldID.available(on: day).filter { isUnlocked($0) }
    }

    /// The scenery to show for a saved world choice.
    func effective(_ world: WorldID) -> WorldID {
        WorldAccess.effective(world, unlocked: { isUnlocked($0) })
    }

    var hasClaimedFreePack: Bool { claimedPack != nil }

    /// Bought Kern while it had a price, so every world is theirs.
    var isPaidBuyer: Bool { grandfathered }

    /// Each pack is already theirs, one by one, so Every World would open nothing today and the screen leaves it out.
    var hasEveryPackSeparately: Bool { !everythingUnlocked && WorldPack.allCases.allSatisfy(ownedPacks.contains) }

    /// Paid for something: a pack, Every World, a plan, or the app when it was paid. The free pick alone does not count.
    var ownsSomething: Bool { everythingUnlocked || !purchased.isEmpty }

    // MARK: Lifecycle

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let tx) = result { await tx.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        #if DEBUG
        if Self.hermeticUnlocked { return }
        #endif
        // Prices are asked for at once: Apple's install record may not hold them back.
        async let found: Void = loadMissingPrices()
        // Once verified, a paid buyer stays one: an offline, failed or
        // TestFlight answer must never lock their worlds again.
        let isPaidBuyer = WorldAccess.isGrandfathered(await source.originalInstall())
        let ids = await source.purchasedProductIDs()
        setPurchased(Set(ids.compactMap(WorldPack.pack(forProductID:))), everyWorld: ids.contains(WorldAccess.everyWorldProductID),
                     grandfathered: grandfathered || isPaidBuyer)
        await found
    }

    private func loadMissingPrices() async {
        if prices.isEmpty { prices = await source.prices() }
    }

    func buy(_ pack: WorldPack) async {
        guard await purchase(pack.productID) else { return }
        setPurchased(purchased.union([pack]), everyWorld: ownsEveryWorld, grandfathered: grandfathered)
    }

    func buyEveryWorld() async {
        guard await purchase(WorldAccess.everyWorldProductID) else { return }
        setPurchased(purchased, everyWorld: true, grandfathered: grandfathered)
    }

    private func purchase(_ productID: String) async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            return try await source.purchase(productID)
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func restore() async {
        isWorking = true
        defer { isWorking = false }
        await source.sync()
        await refresh()
        if purchased.isEmpty && !ownsEveryWorld && !grandfathered {
            message = String(localized: "No earlier purchase was found for this Apple Account.")
        }
    }

    /// Spends the one free claim on `pack`. Returns false if it was already used.
    @discardableResult
    func claimFree(_ pack: WorldPack) -> Bool {
        guard claimStore.claim(pack) else { return false }
        claimedPack = claimStore.current()
        applyOwned()
        return true
    }

    /// Re-reads the claim (iCloud may have delivered one from another device).
    func refreshClaim() {
        claimedPack = claimStore.current()
        applyOwned()
    }

    /// Re-reads the bundle sources (their cached answer changed).
    func reevaluateBundles() { applyBundles() }

    // MARK: Private

    private func setPurchased(_ packs: Set<WorldPack>, everyWorld: Bool, grandfathered value: Bool) {
        purchased = packs
        ownsEveryWorld = everyWorld
        grandfathered = value
        defaults.set(packs.map(\.rawValue).sorted(), forKey: Self.purchasedKey)
        defaults.set(everyWorld, forKey: Self.everyWorldKey)
        defaults.set(value, forKey: Self.grandfatheredKey)
        applyOwned()
    }

    private func applyOwned() {
        ownedPacks = purchased.union(claimedPack.map { [$0] } ?? [])
        applyBundles()
    }

    private func applyBundles() {
        everythingUnlocked = grandfathered || ownsEveryWorld || bundles.contains { $0.isActive }
    }
}
