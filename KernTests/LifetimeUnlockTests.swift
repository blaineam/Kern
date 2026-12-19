import Foundation
import MillerSuite
import Testing
@testable import Kern

/// Ultimate Lifetime (one payment, every app and game): the plumbing around the card and the offer-code button.
/// What the store returns is covered where a real StoreKit exists; here the ids and rules that must match App Store Connect.
@Suite @MainActor struct LifetimeUnlockTests {
    private var expectedID: String { WorldAccess.bundleID.replacingOccurrences(of: "-", with: "_") + ".suite.ultimate.lifetime" }

    @Test func theLifetimeProductIsListedForSaleForUltimateOnly() {
        let ids = PlayerWonAccess.sellableProductIDs
        #expect(ids.filter { SuiteProductID.parse($0)?.period == .lifetime } == [expectedID])
        #expect(SuiteProductID.parse(expectedID)?.tier == .ultimate)
        #expect(SuiteProductID.parse(expectedID)?.belongs(to: WorldAccess.bundleID) == true)
    }

    @Test func noLifetimeForPlayerWonOrTheSuiteTier() {
        #expect(SuiteProductID.parse(WorldAccess.bundleID + ".suite.playerwon.lifetime") == nil)
        #expect(SuiteProductID.parse(WorldAccess.bundleID + ".suite.suite.lifetime") == nil)
    }

    @Test func theCardIsHiddenUntilTheStoreReturnsTheProduct() {
        let playerWon = PlayerWonAccess(suite: nil, defaults: UserDefaults(suiteName: "kern.lifetime.\(UUID().uuidString)")!)
        #expect(playerWon.lifetimeProduct == nil, "no store products yet, so no lifetime card")
    }

    @Test func theRedeemSheetIsOfferedOnIPhoneAndIPad() {
        #expect(SuiteOfferCode.isSupported)
    }

    @Test func theLifetimeCopyIsTranslatedAndCarriesNoPrice() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Kern/Resources/Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        let strings = try #require((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: [String: Any]])
        for key in ["Ultimate Lifetime", "One payment. Every app and game, for good.", "Buy for %@", "Redeem offer code", SuiteCopy.lifetimeNote] {
            let locs = try #require(strings[key]?["localizations"] as? [String: Any], "missing string: \(key.prefix(40))")
            for locale in ["de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans"] {
                #expect(locs[locale] != nil, "\(key.prefix(40)) has no \(locale)")
            }
        }
        #expect(!SuiteCopy.lifetimeNote.contains("$"))
    }
}
