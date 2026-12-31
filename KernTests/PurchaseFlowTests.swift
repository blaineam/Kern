import XCTest
import StoreKit
import StoreKitTest
@testable import Kern

/// The real StoreKit source for everything a simulator with no Apple Account can answer: products, buying and
/// entitlements. Apple's two account calls wait there for a sign-in that never comes, so they are stood in for:
/// `AppStore.sync()` (that restore asks for it is still checked) and `AppTransaction` (no verified answer; the
/// earlier-buyer rule has its own tests).
private struct NoAccountSource: WorldPackEntitlementSource {
    final class Asked: @unchecked Sendable { var sync = false }
    let real = StoreKitWorldPackSource()
    let asked = Asked()
    func originalInstall() async -> OriginalInstall? { nil }
    func purchasedProductIDs() async -> Set<String> { await real.purchasedProductIDs() }
    func prices() async -> [String: String] { await real.prices() }
    func purchase(_ productID: String) async throws -> Bool {
        let bought = try await real.purchase(productID)
        print("paywall step: bought \(productID) \(bought)")
        return bought
    }
    func sync() async { asked.sync = true }
}

/// Every purchase the paywall sells, made for real against Kern.storekit: each pack through the app's own store
/// (buy, unlock, then restore on a fresh install), and each plan as a StoreKit entitlement. What a plan unlocks needs
/// an Apple-signed receipt, so that is covered by the entitlement tests with a test trust, not here.
@MainActor
final class PurchaseFlowTests: XCTestCase {
    private func session() throws -> SKTestSession {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Kern.storekit")
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    private func owned() async -> Set<String> {
        var ids = Set<String>()
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result { ids.insert(tx.productID) }
        }
        return ids
    }

    private func scratch() -> UserDefaults {
        let name = "purchases.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testEveryPackBuysUnlocksAndRestores() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let source = NoAccountSource()
        let make = { WorldPackStore(source: source,
                                    claim: FreePackClaim(backends: [InMemoryClaimBackend()]), defaults: self.scratch()) }
        let store = make()
        XCTAssertEqual(WorldPack.allCases.count, 5)
        for pack in WorldPack.allCases {
            let before = store.ownedPacks.contains(pack)
            XCTAssertFalse(before, "\(pack.rawValue) starts locked")
            print("paywall step: buying \(pack)")
            await store.buy(pack)
            XCTAssertNil(store.message)
            XCTAssertTrue(store.ownedPacks.contains(pack), "\(pack.rawValue) unlocks when bought")
        }
        let reinstalled = make()
        print("paywall step: restoring")
        await reinstalled.restore()
        XCTAssertTrue(source.asked.sync, "restore asks Apple")
        XCTAssertEqual(reinstalled.ownedPacks, Set(WorldPack.allCases), "every pack comes back")
    }

    func testEveryWorldBuysUnlocksAndRestores() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let source = NoAccountSource()
        let make = { WorldPackStore(source: source,
                                    claim: FreePackClaim(backends: [InMemoryClaimBackend()]), defaults: self.scratch()) }
        let store = make()
        let prices = await source.prices()
        XCTAssertEqual(Set(prices.keys), Set(WorldAccess.ownProductIDs), "the unlock and every pack are in the StoreKit configuration")
        XCTAssertFalse(store.isUnlocked(WorldPack.winter), "starts locked")
        await store.buyEveryWorld()
        XCTAssertNil(store.message)
        XCTAssertTrue(store.ownsEveryWorld)
        XCTAssertTrue(WorldPack.allCases.allSatisfy { store.isUnlocked($0) }, "one payment opens every pack")
        let now = await owned()
        XCTAssertEqual(now, [WorldAccess.everyWorldProductID])
        let reinstalled = make()
        await reinstalled.restore()
        XCTAssertTrue(source.asked.sync, "restore asks Apple")
        XCTAssertTrue(reinstalled.ownsEveryWorld && reinstalled.everythingUnlocked, "it comes back")
    }

    func testEveryPlanCanBeBought() async throws {
        let session = try session()
        defer { session.clearTransactions() }
        let ids = PlayerWonAccess.sellableProductIDs
        let products = try await Product.products(for: ids)
        XCTAssertEqual(Set(products.map(\.id)), Set(ids), "every plan is in the StoreKit configuration")
        XCTAssertEqual(products.count, 5, "two yearly, two monthly and lifetime")
        for product in products.sorted(by: { $0.id < $1.id }) {
            session.clearTransactions()
            guard case .success(let result) = try await product.purchase(), case .verified(let tx) = result else {
                return XCTFail("\(product.id) did not complete")
            }
            await tx.finish()
            let now = await owned()
            XCTAssertTrue(now.contains(product.id), "\(product.id) is not an entitlement after buying")
        }
    }
}
