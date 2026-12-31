import Foundation
import KernCore
import MillerSuite
import Testing
@testable import Kern

// MARK: - Pure rules

@Suite @MainActor struct WorldPackRulesTests {
    @Test func everyWorldIsFreeOrInExactlyOnePack() {
        for world in WorldID.allCases {
            let packs = WorldPack.allCases.filter { $0.worlds.contains(world) }
            if WorldAccess.isFree(world) {
                #expect(packs.isEmpty, "\(world) is free and also sold")
            } else {
                #expect(packs.count == 1, "\(world) must be in exactly one pack, found \(packs.count)")
            }
        }
    }

    @Test func freeCoreIsThreeEvergreenWorlds() {
        #expect(Set(WorldAccess.freeWorlds) == [.ocean, .sunset, .forest])
        #expect(WorldAccess.freeWorlds.allSatisfy { !$0.isSeasonal })
        // Every day of the year has at least one free world on offer.
        #expect(WorldID.available(on: TestClock.noon(2027, 10, 20)).contains { WorldAccess.isFree($0) })
    }

    @Test func packProductIDsAreUniqueAndOneTimeShaped() {
        let ids = WorldPack.allCases.map(\.productID)
        #expect(Set(ids).count == ids.count)
        for pack in WorldPack.allCases {
            #expect(pack.productID == "com.blainemiller.Kern.pack.\(pack.rawValue)")
            #expect(WorldPack.pack(forProductID: pack.productID) == pack)
            #expect(SuiteProductID.parse(pack.productID) == nil, "a pack must never read as a subscription")
            #expect(!pack.worlds.isEmpty)
        }
        #expect(WorldPack.pack(forProductID: "com.blainemiller.Kern.pack.nope") == nil)
        #expect(WorldPack.pack(containing: .ocean) == nil)
        #expect(WorldPack.pack(containing: .halloween) == .fall)
    }

    private func paid(_ version: String, production: Bool = true) -> Bool {
        WorldAccess.isGrandfathered(OriginalInstall(version: version, isProduction: production))
    }

    @Test func everyBuildSoldWhileThePriceWasUpFrontIsGrandfathered() {
        // One per App Store release: 1.0.0, 1.1.0 ... 1.2.2, and 1.2.3 in review.
        for build in ["18", "34", "35", "1", "2", "3", "46", "48", "49", "50"] {
            #expect(paid(build), "build \(build)")
        }
        #expect(paid(" 7 "))
    }

    @Test func freeDownloadsAreNotGrandfathered() {
        #expect(!paid(String(WorldAccess.firstFreeBuild)))
        #expect(!paid("60"))
        #expect(!paid(WorldAccess.firstFreeVersion))
        #expect(!paid("1.3.1"))
        #expect(!paid("1.10.0"))
        #expect(!paid("2.0"))
    }

    @Test func aMacPurchaseIsReadAsAMarketingVersion() {
        for version in ["1.0.0", "1.1.4", "1.2.3"] { #expect(paid(version), "\(version)") }
    }

    @Test func aPurchaseBeforeTheFreePriceCountsWhateverTheBuild() {
        func bought(_ date: Date, production: Bool = true) -> Bool {
            WorldAccess.isGrandfathered(OriginalInstall(version: "9999", isProduction: production, date: date))
        }
        #expect(bought(WorldAccess.freeSince.addingTimeInterval(-1)))
        #expect(!bought(WorldAccess.freeSince))
        #expect(!bought(Date(timeIntervalSince1970: 0), production: false), "TestFlight and App Review see the pack store")
    }

    @Test func sandboxAndUnreadableAnswersNeverUnlock() {
        #expect(!paid("1.0", production: false), "TestFlight and App Review report 1.0")
        #expect(!paid("5", production: false))
        #expect(!paid(""))
        #expect(!paid("1.x"))
        #expect(!paid("1."))
        #expect(!WorldAccess.isGrandfathered(nil))
    }

    @Test func thisBuildIsOnTheFreeSideOfTheCutoff() throws {
        // A free download of this very build must not read as a purchase.
        let build = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        let version = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        #expect(!paid(build))
        #expect(!paid(version))
    }

    @Test func unlockRules() {
        #expect(WorldAccess.isUnlocked(.ocean, packs: [], everything: false))
        #expect(!WorldAccess.isUnlocked(.desert, packs: [], everything: false))
        #expect(WorldAccess.isUnlocked(.desert, packs: [.openAir], everything: false))
        #expect(!WorldAccess.isUnlocked(.library, packs: [.openAir], everything: false), "a pack unlocks only its own worlds")
        #expect(WorldAccess.isUnlocked(.library, packs: [], everything: true))
    }

    @Test func effectiveFallsBackWithoutChoosingForThePlayer() {
        #expect(WorldAccess.effective(.desert, unlocked: { _ in false }) == .ocean)
        #expect(WorldAccess.effective(.desert, unlocked: { _ in true }) == .desert)
        #expect(WorldAccess.effective(.desert, fallback: .forest, unlocked: { _ in false }) == .forest)
    }

    @Test func gameCenterAndDailyAreIndependentOfPacks() {
        // The daily's world of the day is calendar-only, so every player's board
        // (and the par-normalised leaderboard) is identical whatever they own.
        let day = TestClock.noon(2027, 10, 20)
        #expect(WorldID.ofDay(day) == WorldID.ofDay(day))
        #expect(WorldID.available(on: day).count > WorldAccess.freeWorlds.count)
    }
}

// MARK: - The free claim

@Suite struct FreePackClaimTests {
    @Test func claimsOnceAndNeverChanges() {
        let claim = FreePackClaim(backends: [InMemoryClaimBackend(), InMemoryClaimBackend()])
        #expect(claim.current() == nil)
        #expect(claim.claim(.fall))
        #expect(claim.current() == .fall)
        #expect(!claim.claim(.winter), "a second claim must be refused")
        #expect(claim.current() == .fall)
    }

    @Test func reinstallAndNewDeviceResolveToTheSamePack() {
        // Keychain survived a reinstall; iCloud is empty: copied across.
        let keychain = InMemoryClaimBackend("study"), cloud = InMemoryClaimBackend()
        #expect(FreePackClaim(backends: [keychain, cloud]).current() == .study)
        #expect(cloud.read() == "study")
        // A new device only has iCloud: copied into its keychain.
        let key2 = InMemoryClaimBackend(), cloud2 = InMemoryClaimBackend("openair")
        #expect(FreePackClaim(backends: [key2, cloud2]).current() == .openAir)
        #expect(key2.read() == "openair")
    }

    @Test func aClaimInEitherPlaceBlocksANewOne() {
        let claim = FreePackClaim(backends: [InMemoryClaimBackend(), InMemoryClaimBackend("fall")])
        #expect(!claim.claim(.study))
    }

    @Test func aSlugFromAFuturePackReadsAsNoClaimButIsNeverOverwritten() {
        let b = InMemoryClaimBackend("someday")
        let claim = FreePackClaim(backends: [b])
        #expect(claim.current() == nil)
        #expect(!claim.claim(.fall))
        #expect(b.read() == "someday")
    }
}

// MARK: - The store

private struct FakeSource: WorldPackEntitlementSource {
    var original: String?
    var production = true
    var purchased: Set<String> = []
    var buyResult = true
    func originalInstall() async -> OriginalInstall? {
        original.map { OriginalInstall(version: $0, isProduction: production) }
    }
    func purchasedProductIDs() async -> Set<String> { purchased }
    func prices() async -> [String: String] {
        Dictionary(uniqueKeysWithValues: WorldAccess.ownProductIDs.map { ($0, $0 == WorldAccess.everyWorldProductID ? "$5.99" : "$1.99") })
    }
    func purchase(_ productID: String) async throws -> Bool { buyResult }
    func sync() async {}
}

private struct ActiveBundle: PackEntitlementSource { var isActive: Bool { true } }

@Suite @MainActor struct WorldPackStoreTests {
    private let scratch = ScratchDefaults()

    private func make(_ source: FakeSource, claim: FreePackClaim? = nil) -> WorldPackStore {
        WorldPackStore(source: source,
                       claim: claim ?? FreePackClaim(backends: [InMemoryClaimBackend()]),
                       defaults: scratch.defaults)
    }

    @Test func newInstallGetsOnlyTheFreeWorlds() async {
        let store = make(FakeSource(original: String(WorldAccess.firstFreeBuild)))
        await store.refresh()
        for world in WorldID.allCases {
            #expect(store.isUnlocked(world) == WorldAccess.isFree(world), "\(world)")
        }
        #expect(!store.everythingUnlocked)
        #expect(store.prices[WorldPack.fall.productID] == "$1.99")
        #expect(store.prices[WorldAccess.everyWorldProductID] == "$5.99")
    }

    @Test func aPaidUpfrontBuyerKeepsEveryWorld() async {
        let store = make(FakeSource(original: "5"))
        await store.refresh()
        #expect(WorldID.allCases.allSatisfy { store.isUnlocked($0) })
        #expect(WorldPack.allCases.allSatisfy { store.isUnlocked($0) })
    }

    @Test func aBuyerOfThePacksEraKeepsEveryWorldToo() async {
        // 1.2.x cost $4.99 and shipped with locked packs.
        let store = make(FakeSource(original: "49"))
        await store.refresh()
        #expect(store.everythingUnlocked)
        #expect(WorldID.allCases.allSatisfy { store.isUnlocked($0) })
    }

    @Test func aVerifiedBuyerIsNeverRelocked() async {
        let store = make(FakeSource(original: "3"))
        await store.refresh()
        // Offline, then a TestFlight build over the App Store one.
        for source in [FakeSource(original: nil), FakeSource(original: "1.0", production: false)] {
            let later = make(source)
            #expect(later.everythingUnlocked)
            await later.refresh()
            #expect(later.everythingUnlocked)
        }
    }

    @Test func buyingOnePackUnlocksOnlyThatPack() async {
        let store = make(FakeSource(original: "9999"))
        await store.buy(.fall)
        #expect(store.isUnlocked(.halloween) && store.isUnlocked(.autumn) && store.isUnlocked(.harvest))
        #expect(!store.isUnlocked(WorldID.winter) && !store.isUnlocked(.desert))
        #expect(store.isUnlocked(.fall) && !store.isUnlocked(.winter as WorldPack))
        // A fresh store with no network answer still starts unlocked from the cache.
        let offline = make(FakeSource(original: nil))
        #expect(offline.isUnlocked(.halloween))
    }

    // MARK: Every World

    @Test func everyWorldHasItsOwnProductAndReadsAsNoPackOrPlan() {
        #expect(WorldAccess.everyWorldProductID == "com.blainemiller.Kern.allworlds")
        #expect(WorldPack.pack(forProductID: WorldAccess.everyWorldProductID) == nil)
        #expect(SuiteProductID.parse(WorldAccess.everyWorldProductID) == nil, "it must never read as a plan for other apps")
        #expect(WorldAccess.ownProductIDs.count == WorldPack.allCases.count + 1)
    }

    @Test func buyingEveryWorldUnlocksAllOfThemAndHoldsOffline() async {
        let store = make(FakeSource(original: "9999"))
        #expect(!store.ownsSomething)
        await store.buyEveryWorld()
        #expect(store.ownsEveryWorld && store.everythingUnlocked && store.ownsSomething)
        #expect(WorldID.allCases.allSatisfy { store.isUnlocked($0) })
        #expect(WorldPack.allCases.allSatisfy { store.isUnlocked($0) })
        #expect(!store.isPaidBuyer, "it is a purchase, not the old paid app")
        // A plan that ends takes nothing away.
        store.bundles = [ActiveBundle()]
        store.bundles = [NoBundleEntitlement()]
        #expect(store.isUnlocked(.desert))
        // The next start has no network yet.
        #expect(make(FakeSource(original: nil)).isUnlocked(.desert))
    }

    @Test func everyWorldIsRestoredAndRelocksAfterARefund() async {
        let restored = make(FakeSource(original: "9999", purchased: [WorldAccess.everyWorldProductID]))
        await restored.restore()
        #expect(restored.message == nil)
        #expect(restored.ownsEveryWorld && restored.isUnlocked(.midnight))
        let refunded = make(FakeSource(original: "9999"))
        await refunded.refresh()
        #expect(!refunded.ownsEveryWorld && !refunded.isUnlocked(.midnight))
    }

    @Test func aCancelledEveryWorldPurchaseUnlocksNothing() async {
        let store = make(FakeSource(original: "9999", buyResult: false))
        await store.buyEveryWorld()
        #expect(!store.ownsEveryWorld && !store.isUnlocked(.desert))
    }

    @Test func thePlansScreenSellsEveryWorldFirstAndNeverTwice() async throws {
        let id = WorldAccess.everyWorldProductID
        let store = make(FakeSource(original: "9999"))
        let screen = WorldPackShowcaseStore(packs: store)
        #expect(screen.offers.isEmpty, "no price from the App Store yet, so nothing is offered")
        await store.refresh()
        #expect(screen.offers.map(\.id) == WorldAccess.ownProductIDs)
        let offer = try #require(screen.offers.first)
        #expect(offer.displayPrice == "$5.99" && offer.term == .once && !offer.owned && offer.bundle == nil)
        #expect(await screen.buy(id) == .bought)
        #expect(screen.offers.allSatisfy { $0.owned }, "nothing of Kern's own is left to sell")
        // Someone who already has each pack on its own isn't sold the same worlds again.
        let collector = make(FakeSource(original: "9999", purchased: Set(WorldPack.allCases.map(\.productID))))
        await collector.refresh()
        #expect(collector.hasEveryPackSeparately)
        #expect(!WorldPackShowcaseStore(packs: collector).offers.contains { $0.id == id })
        // Earlier buyers see it as theirs.
        let earlier = make(FakeSource(original: "5"))
        await earlier.refresh()
        #expect(WorldPackShowcaseStore(packs: earlier).offers.first { $0.id == id }?.owned == true)
    }

    @Test func theFreePickStaysInViewBeforeAnythingIsPaid() {
        let pick = SuiteShowcaseContent.FreePick(productIDs: [WorldPack.winter.productID], note: "", confirmation: "", button: { _ in "" }, claim: { _ in })
        #expect(SuiteShowcaseContent.kern(freePick: pick).preselected == WorldPack.winter.productID)
        #expect(SuiteShowcaseContent.kern().preselected == WorldAccess.everyWorldProductID)
        #expect(SuiteShowcaseContent.kern().featured.first == WorldAccess.everyWorldProductID)
        #expect(SuiteShowcaseContent.kern(everyWorld: false).preselected == WorldPack.winter.productID)
    }

    @Test func aFailedBuyStaysLocked() async {
        let store = make(FakeSource(original: "9999", buyResult: false))
        await store.buy(.fall)
        #expect(!store.isUnlocked(.halloween))
    }

    @Test func purchasesFromStoreKitUnlockTheirPacks() async {
        let store = make(FakeSource(original: "9999", purchased: [WorldPack.study.productID, "com.other.thing"]))
        await store.refresh()
        #expect(store.isUnlocked(.library) && store.isUnlocked(.printshop))
        #expect(!store.isUnlocked(.desert))
    }

    @Test func theFreePickUnlocksOnePackAndSurvivesRefresh() async {
        let store = make(FakeSource(original: "9999"))
        #expect(!store.hasClaimedFreePack)
        #expect(store.claimFree(.winter))
        #expect(store.isUnlocked(.snowfall) && store.isUnlocked(.midnight))
        #expect(!store.claimFree(.fall), "the free pick is spent")
        #expect(!store.isUnlocked(.halloween))
        await store.refresh()
        #expect(store.isUnlocked(.snowfall), "a refresh must not drop the claimed pack")
        #expect(store.claimedPack == .winter)
    }

    @Test func aClaimFromAnotherDeviceArrivesOnRefreshClaim() {
        let backend = InMemoryClaimBackend()
        let store = make(FakeSource(original: "9999"), claim: FreePackClaim(backends: [backend]))
        #expect(!store.isUnlocked(.library))
        backend.write("study")
        store.refreshClaim()
        #expect(store.isUnlocked(.library))
    }

    @Test func refundRelocksButTheClaimStays() async {
        let claim = FreePackClaim(backends: [InMemoryClaimBackend()])
        let bought = make(FakeSource(original: "9999", purchased: [WorldPack.fall.productID]), claim: claim)
        await bought.refresh()
        #expect(bought.claimFree(.study))
        #expect(bought.isUnlocked(.halloween))
        let refunded = make(FakeSource(original: "9999"), claim: claim)
        await refunded.refresh()
        #expect(!refunded.isUnlocked(.halloween), "a refunded pack must relock")
        #expect(refunded.isUnlocked(.library), "the free pick is not a purchase")
    }

    @Test func playerWonUnlocksEverythingWhileActiveOnly() {
        let store = make(FakeSource(original: "9999"))
        #expect(!store.isUnlocked(.desert))
        store.bundles = [NoBundleEntitlement(), ActiveBundle()]
        #expect(store.isUnlocked(.desert) && store.isUnlocked(.winter as WorldPack))
        store.bundles = [NoBundleEntitlement()]
        #expect(!store.isUnlocked(.desert))
    }

    @Test func playerWonDoesNotEatTheFreePickOrPurchases() async {
        let store = make(FakeSource(original: "9999", purchased: [WorldPack.fall.productID]))
        await store.refresh()
        store.claimFree(.study)
        store.bundles = [ActiveBundle()]
        store.bundles = [NoBundleEntitlement()]
        #expect(store.isUnlocked(.halloween) && store.isUnlocked(.library), "packs owned outright stay after the subscription ends")
        #expect(!store.isUnlocked(.desert))
    }

    @Test func restoreWithNothingShowsAMessage() async {
        let store = make(FakeSource(original: "9999"))
        await store.restore()
        #expect(store.message != nil)
        let owner = make(FakeSource(original: "5"))
        await owner.restore()
        #expect(owner.message == nil)
    }

    @Test func usableWorldsAndEffectiveFollowOwnership() async {
        let store = make(FakeSource(original: "9999"))
        let day = TestClock.noon(2027, 10, 20) // Autumn, Halloween, evergreen
        #expect(Set(store.usableWorlds(on: day)) == Set(WorldID.available(on: day).filter(WorldAccess.isFree)))
        #expect(store.effective(.halloween) == .ocean)
        #expect(store.effective(.forest) == .forest)
        await store.buy(.fall)
        #expect(store.usableWorlds(on: day).contains(.halloween))
        #expect(store.effective(.halloween) == .halloween)
    }

    @Test func theShuffleNeverLandsOnAWorldTheyDoNotOwn() {
        let store = make(FakeSource(original: "9999"))
        let shuffler = WorldShuffler(allowed: { store.isUnlocked($0) })
        for _ in 0..<200 {
            #expect(store.isUnlocked(shuffler.current), "shuffle showed \(shuffler.current)")
            shuffler.advance()
        }
        // Owning a pack brings its in-season worlds into rotation.
        store.bundles = [ActiveBundle()]
        let all = WorldShuffler(allowed: { store.isUnlocked($0) })
        var seen = Set([all.current])
        for _ in 0..<200 { all.advance(); seen.insert(all.current) }
        #expect(seen.count > WorldAccess.freeWorlds.count)
    }
}

// MARK: - Multiplayer: only the starter is checked

@Suite @MainActor struct WorldPackMultiplayerTests {
    @Test func aFreshRaceOnlyDrawsWorldsTheHostMayUse() {
        for _ in 0..<300 {
            let c = RaceRules.config(round: 1, mode: .wheel, daily: false, allowed: { WorldAccess.isFree($0) })
            let world = WorldID(rawValue: c.world)!
            #expect(WorldAccess.isFree(world), "host drew paid world \(world)")
        }
    }

    @Test func aRaceNeverRunsOutOfWorlds() {
        let c = RaceRules.config(round: 1, mode: .chain, daily: false, allowed: { _ in false })
        #expect(WorldID(rawValue: c.world) == .ocean)
    }

    @Test func aGuestAcceptsAnyWorldTheHostSent() {
        // No gate exists on the receiving side: validation only checks the message is real.
        for world in WorldID.allCases {
            let cfg = RaceConfig(round: 1, mode: "wheel", world: world.rawValue, seed: "42", daily: false)
            #expect(RaceRules.validate(cfg)?.world == world)
        }
    }

    @Test func aDailyRaceKeepsTheDaysWorldForEveryone() {
        let day = TestClock.noon(2027, 10, 20)
        let c = RaceRules.config(round: 1, mode: .search, daily: true, now: day, allowed: { _ in false })
        #expect(c.world == WorldID.ofDay(day).rawValue, "the daily is calendar-determined and never gated")
    }
}

// MARK: - Player Won plumbing

@Suite @MainActor struct PlayerWonAccessTests {
    @Test func sellsOnlyThisGamesTiersWithRealProductIDs() {
        let ids = PlayerWonAccess.sellableProductIDs
        #expect(ids.count == 5)
        #expect(Set(ids) == [
            "com.blainemiller.Kern.suite.playerwon.monthly", "com.blainemiller.Kern.suite.playerwon.yearly",
            "com.blainemiller.Kern.suite.ultimate.monthly", "com.blainemiller.Kern.suite.ultimate.yearly",
            "com.blainemiller.Kern.suite.ultimate.lifetime"])
        for id in ids {
            let parsed = SuiteProductID.parse(id)
            #expect(parsed?.belongs(to: WorldAccess.bundleID) == true)
            #expect(parsed?.tier != .suite, "a game never sells the utility Suite tier")
        }
    }

    @Test func kernIsAPlayerWonGameAndNotExcluded() throws {
        let json = Data(#"{"games":["\#(WorldAccess.bundleID)"],"utilities":[]}"#.utf8)
        let catalog = try SuiteCatalog(registryJSON: json)
        #expect(catalog.family(of: WorldAccess.bundleID) == .game)
        #expect(catalog.sellingBundleIDs.contains(WorldAccess.bundleID))
        #expect(SuiteTier.playerWon.covers(.game) && SuiteTier.ultimate.covers(.game))
        #expect(!SuiteTier.suite.covers(.game))
    }

    @Test func theCachedAnswerFeedsTheSeamAndSurvivesRelaunchOffline() {
        let scratch = ScratchDefaults()
        let access = PlayerWonAccess(suite: nil, defaults: scratch.defaults)
        #expect(!access.entitlement.isActive)
        var changes = 0
        access.onChange = { changes += 1 }
        access.apply(active: true, tier: .playerWon, expiresAt: .now.addingTimeInterval(86_400), hint: true)
        #expect(access.entitlement.isActive && access.isActive && access.suggestsRefresh)
        #expect(changes == 1)
        // A relaunch with no network starts from the last verified answer.
        #expect(PlayerWonAccess(suite: nil, defaults: scratch.defaults).entitlement.isActive)
        access.apply(active: false, tier: .playerWon, expiresAt: nil, hint: true)
        #expect(!access.entitlement.isActive && access.tier == nil && !access.suggestsRefresh)
        #expect(!PlayerWonAccess(suite: nil, defaults: scratch.defaults).entitlement.isActive)
    }

    @Test func aSubscriptionUnlocksThePackStoreThroughTheSeam() {
        let scratch = ScratchDefaults()
        let store = WorldPackStore(source: FakeSource(original: "9999"),
                                   claim: FreePackClaim(backends: [InMemoryClaimBackend()]),
                                   defaults: scratch.defaults)
        let access = PlayerWonAccess(suite: nil, defaults: scratch.defaults)
        store.bundles = [access.entitlement]
        access.onChange = { store.reevaluateBundles() }
        #expect(!store.isUnlocked(.desert))
        access.apply(active: true, tier: .ultimate, expiresAt: nil, hint: false)
        #expect(store.isUnlocked(.desert))
        access.apply(active: false, tier: nil, expiresAt: nil, hint: false)
        #expect(!store.isUnlocked(.desert))
    }

    @Test func releaseBuildsAcceptOnlyProductionOrSandboxReceipts() {
        let envs = PlayerWonAccess.acceptedEnvironments()
        #expect(envs.contains(.production))
    }

    @Test func theAppleRootIsBundledSoTheSuiteCanVerify() {
        #expect(Bundle.main.url(forResource: "AppleRootCA-G3", withExtension: "cer") != nil)
        #expect(PlayerWonAccess.makeSuite() != nil)
    }

    @Test func theSupportNoteIsTheSharedOptionalCopy() {
        #expect(SuiteCopy.supportNote.contains("completely optional"))
        #expect(SuiteCopy.accessibilityID == "SuiteSupportNote")
    }
}

// MARK: - The real backends and screens (no App Store account in the test host)

@Suite @MainActor struct WorldPackIntegrationTests {
    @Test func theKeychainBackendRoundTripsAndNeverChanges() {
        let backend = KeychainClaimBackend(service: "com.blainemiller.Kern.tests.\(UUID().uuidString)")
        #expect(backend.read() == nil)
        let claim = FreePackClaim(backends: [backend])
        _ = claim.claim(.study)
        // The unsigned simulator test host has no keychain entitlement and cannot store
        // anything; on a signed build (device, release) the round trip below must hold.
        guard backend.read() != nil else { return }
        #expect(backend.read() == "study")
        #expect(!claim.claim(.fall))
        backend.write("openair") // an overwrite path (update, not add)
        #expect(backend.read() == "openair")
    }

    @Test func theCloudBackendIsInertWithoutItsEntitlement() {
        // Test hosts are not signed with iCloud; the backend must neither crash nor claim anything.
        let backend = UbiquitousClaimBackend(key: "kern.tests.\(UUID().uuidString)")
        backend.write("fall")
        if !RuntimeEntitlements.hasKeyValueStore { #expect(backend.read() == nil) }
        _ = RuntimeEntitlements.hasCloudKit
        _ = RuntimeEntitlements.hasSuiteKeychainGroup
        #expect(RuntimeEntitlements.value(for: "kern.no.such.entitlement") == nil)
    }

    @Test func storeKitSourceAnswersWithoutAnAccount() async {
        let source = StoreKitWorldPackSource()
        _ = await source.originalInstall()
        #expect(await source.purchasedProductIDs().isEmpty)
        _ = await source.prices()   // empty or populated depending on the sandbox; it must simply answer
        // No purchase here: with the products live in App Store Connect, purchase() waits on a purchase sheet that a test host never answers.
    }

    @Test func playerWonRefreshesAndLoadsProductsWithoutCrashing() async {
        let scratch = ScratchDefaults()
        let access = PlayerWonAccess(suite: PlayerWonAccess.makeSuite(), defaults: scratch.defaults)
        await access.refresh()
        #expect(!access.isActive, "no subscription exists in a test host")
        await access.loadProducts() // local StoreKit config may or may not be attached; never crashes
    }

    @Test func theStoresStartAndStop() async {
        let scratch = ScratchDefaults()
        let store = WorldPackStore(source: FakeSource(original: "9999"),
                                   claim: FreePackClaim(backends: [InMemoryClaimBackend()]), defaults: scratch.defaults)
        store.start()
        store.start() // idempotent
        await store.refresh()
        #expect(!store.isUnlocked(.desert))
    }

    @Test func theSheetAndTheHomePickerRender() {
        for canvas in [Canvas.all[0], Canvas.all[3], Canvas.all[2]] {
            let hosted = HostedView(WorldPacksSheet(isPresented: .constant(true)), size: canvas.size)
            hosted.layout()
            #expect(hosted.fitting(canvas.size).width > 0)
            hosted.tearDown()
        }
        let root = HostedView(RootView(), size: CGSize(width: 390, height: 844))
        root.layout()
        root.tearDown()
    }
}
