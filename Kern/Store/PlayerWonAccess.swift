//
//  PlayerWonAccess.swift
//  Kern
//
//  Player Won: the subscription (no lifetime) that unlocks every game in the
//  bundle, Kern included, while it is active. All verification lives in the
//  shared `MillerSuite` package: Apple's own signed receipts, checked against
//  the bundled Apple Root CA G3, shared between the owner's apps through the
//  keychain access group and CloudKit. This file only plugs the answer into
//  Kern's `PackEntitlementSource` seam as a cached Bool, refreshed at launch,
//  on foreground and on `Transaction.updates`.
//

import Foundation
import MillerSuite
import Observation
import StoreKit
import os

/// The actor's answer, cached in a Bool so gating code stays synchronous.
final class PlayerWonEntitlement: PackEntitlementSource, @unchecked Sendable {
    private let flag = OSAllocatedUnfairLock(initialState: false)
    var isActive: Bool { flag.withLock { $0 } }
    func set(_ value: Bool) { flag.withLock { $0 = value } }
}

/// Everything the world-pack sheet needs to sell and reflect Player Won.
@Observable
@MainActor
final class PlayerWonAccess {
    static let shared = PlayerWonAccess()

    /// What the paywall may sell: Player Won and Ultimate, monthly and yearly.
    static let sellableProductIDs: [String] = StoreKitSuiteSource.productIDs(
        bundleID: WorldAccess.bundleID, family: .game)

    private(set) var isActive = false
    private(set) var tier: SuiteTier?
    /// Ultimate Lifetime is owned: there is no plan left to sell this person.
    private(set) var ownsForGood = false
    private(set) var expiresAt: Date?
    private(set) var suggestsRefresh = false
    private(set) var products: [Product] = []
    private(set) var isWorking = false
    var message: String?

    /// Plugs into `WorldPackStore.bundles`.
    nonisolated let entitlement = PlayerWonEntitlement()

    @ObservationIgnored private let suite: SuiteAccess?
    @ObservationIgnored private let cacheKey = "kern.playerwon.active"
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var updates: Task<Void, Never>?
    /// Called after every refresh so the pack store re-evaluates its bundles.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    init(suite: SuiteAccess? = PlayerWonAccess.makeSuite(), defaults: UserDefaults = .standard) {
        self.suite = suite
        self.defaults = defaults
        // Offline start: trust the last verified answer until the first refresh.
        let cached = defaults.bool(forKey: cacheKey)
        isActive = cached
        entitlement.set(cached)
    }

    nonisolated static let suiteKeychainService = "com.blainemiller.suite.entitlement"
    nonisolated static let suiteContainerID = "iCloud.com.blainemiller.suite"

    /// The app list is private: the owner's registry file is bundled at build
    /// time (never committed). Without it Player Won is simply unavailable.
    nonisolated static func loadCatalog() -> SuiteCatalog? {
        guard let url = Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? SuiteCatalog(registryJSON: data)
    }

    /// The suite wiring: Apple trust anchor bundled in the app, the shared
    /// keychain group and CloudKit container, and StoreKit as the own source.
    nonisolated static func makeSuite() -> SuiteAccess? {
        guard let url = Bundle.main.url(forResource: "AppleRootCA-G3", withExtension: "cer"),
              let der = try? Data(contentsOf: url),
              let catalog = loadCatalog() else { return nil }
        let verifier = SuiteVerifier(
            trust: AppleChainTrust(rootCertificateDER: der),
            allowedBundleIDs: catalog.sellingBundleIDs,
            acceptedEnvironments: acceptedEnvironments())
        let teamPrefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String
        let group = RuntimeEntitlements.hasSuiteKeychainGroup ? teamPrefix.map { "\($0)com.blainemiller.suite" } : nil
        // Cross-app sharing needs the entitlements; without them (simulator
        // hosts, unsigned builds) Kern still verifies its own purchases.
        var stores: [any SuiteEntitlementStore] = [KeychainEntitlementStore(accessGroup: group, service: suiteKeychainService)]
        if RuntimeEntitlements.hasCloudKit { stores.append(CloudKitEntitlementStore(containerID: suiteContainerID)) }
        return SuiteAccess(
            verifier: verifier,
            stores: stores,
            own: StoreKitSuiteSource(bundleID: WorldAccess.bundleID),
            catalog: catalog)
    }

    /// Production receipts always count. Debug and Xcode builds also accept
    /// sandbox and Xcode-test receipts, and so do TestFlight and App Review
    /// builds (they carry a sandbox receipt), so a reviewer can try it.
    nonisolated static func acceptedEnvironments() -> Set<SuiteEnvironment> {
        #if DEBUG
        return [.production, .sandbox, .xcode]
        #else
        // KVC: the typed property is deprecated in iOS 18 and warnings are errors.
        let sandbox = (Bundle.main.value(forKey: "appStoreReceiptURL") as? URL)?.lastPathComponent == "sandboxReceipt"
        return sandbox ? [.production, .sandbox] : [.production]
        #endif
    }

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
        if WorldPackStore.hermeticUnlocked { return }
        #endif
        guard let suite else { return }
        await suite.refresh()
        let covered = await suite.covers(bundleID: WorldAccess.bundleID)
        let current = await suite.current
        let hint = await suite.shouldSuggestRefresh()
        apply(active: covered, tier: current?.tier, expiresAt: current?.expiresAt, hint: hint)
        ownsForGood = covered && current?.isLifetime == true
        if products.isEmpty { await loadProducts() }
    }

    func apply(active: Bool, tier: SuiteTier?, expiresAt: Date?, hint: Bool) {
        isActive = active
        self.tier = active ? tier : nil
        self.expiresAt = active ? expiresAt : nil
        suggestsRefresh = active && hint
        defaults.set(active, forKey: cacheKey)
        entitlement.set(active)
        onChange?()
    }

    func loadProducts() async {
        let found = (try? await Product.products(for: Self.sellableProductIDs)) ?? []
        products = found.sorted { $0.price < $1.price }
    }

    /// The one-time Ultimate Lifetime product, once the store returns it.
    var lifetimeProduct: Product? {
        products.first { SuiteProductID.parse($0.id)?.period == .lifetime }
    }

    func buy(_ product: Product) async {
        isWorking = true
        defer { isWorking = false }
        do {
            if case .success(let result) = try await product.purchase() {
                if case .verified(let tx) = result { await tx.finish() }
                await refresh()
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        isWorking = true
        defer { isWorking = false }
        try? await AppStore.sync()
        await refresh()
    }
}

// MARK: - Offering the plans

/// Shows the packs and plans on its own, rarely, to someone who keeps playing and has bought nothing (the shared rule: MillerSuite, SuiteOffer.swift).
/// A solved board is the win; coming home is the calm moment, so it can never land on a board or its result.
@MainActor
enum PlansOffer {
    static let center = makeCenter()

    private static func makeCenter() -> SuiteOfferCenter {
        let center = SuiteOfferCenter(
            policy: SuiteOfferPolicy(appID: WorldAccess.bundleID, rules: SuiteOfferRules(daysOfUse: 1, wins: 1, repeats: [.init(days: 30, wins: 20), .init(days: 90, wins: 20)])),
            productIDs: PlayerWonAccess.sellableProductIDs + WorldPack.allCases.map(\.productID),
            ownership: {
                await WorldPackStore.shared.refresh()
                await PlayerWonAccess.shared.refresh()
                return await .check(alreadyPaid: WorldPackStore.shared.everythingUnlocked)
            })
        #if DEBUG
        center.isEnabled = !UITestMode.isActive && !ScreenshotMode.isActive
        #else
        center.isEnabled = !ScreenshotMode.isActive
        #endif
        return center
    }
}
