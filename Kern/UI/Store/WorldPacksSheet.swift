//
//  WorldPacksSheet.swift
//  Kern
//
//  The one place Kern asks for money: Every World, five world packs, the free pick, Player Won and Ultimate, on the shared showcase
//  paywall (the content is in PaywallContent.swift). Buying stays where it was: packs in `WorldPackStore`, plans in the
//  shared `SuitePaywallModel`.
//

import MillerSuite
import SwiftUI

/// One opening of the sheet. Carried as a sheet item, so the locked pack that was tapped reaches it.
struct WorldPacksRequest: Identifiable {
    var focus: WorldPack? = nil
    var id: String { focus?.rawValue ?? "all" }
}

struct WorldPacksSheet: View {
    @Binding var isPresented: Bool
    /// The locked pack that was tapped, so the screen opens on it.
    var focus: WorldPack? = nil
    @State private var store = WorldPackShowcaseStore.combined()
    private let packs = WorldPackStore.shared

    var body: some View {
        SuiteShowcaseView(store: store, content: .kern(thanks: thanks, freePick: freePick, everyWorld: !packs.hasEveryPackSeparately), style: .kern, focus: focusID) { bought in
            // After a pack the screen stays, because the rest is still for sale. Every World and the plans open every pack.
            if WorldPack.pack(forProductID: bought) == nil { isPresented = false }
        }
        .task {
            PlansOffer.center.plansOpened()
            packs.refreshClaim()
        }
    }

    private var focusID: String? {
        #if DEBUG
        // App Review screenshots: `-PaywallFocus <product id>`.
        if let id = UserDefaults.standard.string(forKey: "PaywallFocus") { return id }
        #endif
        return focus?.productID
    }

    private var thanks: String? {
        packs.isPaidBuyer ? String(localized: "Thank you for buying Kern when it was a paid app.") : nil
    }

    private var freePick: SuiteShowcaseContent.FreePick? {
        guard !packs.hasClaimedFreePack, !packs.everythingUnlocked else { return nil }
        return .init(
            productIDs: Set(WorldPack.allCases.filter { !packs.isUnlocked($0) }.map(\.productID)),
            note: String(localized: "One pack is free. Pick your favorite."),
            confirmation: String(localized: "You can keep one pack free, once. It can't be changed later."),
            button: { id in String(localized: "Keep \(WorldPack.pack(forProductID: id)?.displayName ?? "") free") },
            claim: { [packs] id in if let pack = WorldPack.pack(forProductID: id) { packs.claimFree(pack) } })
    }
}

/// `WorldPackStore` as the showcase needs it.
@MainActor @Observable
final class WorldPackShowcaseStore: SuiteShowcaseStore {
    private let packs: WorldPackStore

    init(packs: WorldPackStore = .shared) { self.packs = packs }

    static func combined() -> SuiteCombinedShowcaseStore {
        let model = SuitePaywallModel(bundleID: WorldAccess.bundleID, family: .game)
        model.onPurchased = { await PlayerWonAccess.shared.refresh() }
        // Nothing is sold twice: Ultimate leaves no plan to sell, and Player Won is not offered to someone who has it.
        let plans = SuiteModelShowcaseStore(model: model) { _, tier in
            let won = PlayerWonAccess.shared
            return won.ownsForGood || (won.isActive && (won.tier == .ultimate || tier == .playerWon))
        }
        return SuiteCombinedShowcaseStore(own: WorldPackShowcaseStore(), bundles: plans)
    }

    var offers: [SuiteShowcaseOffer] {
        let each: [SuiteShowcaseOffer] = WorldPack.allCases.compactMap { pack in
            let owned = packs.isUnlocked(pack)
            // No price yet and not theirs: the App Store hasn't answered, so it isn't offered.
            guard let price = price(for: pack) ?? (owned ? "" : nil) else { return nil }
            return SuiteShowcaseOffer(id: pack.productID, name: pack.displayName,
                                      detail: pack.worlds.count == 2 ? String(localized: "\(pack.worlds.count) worlds")
                                          : pack.worlds.count == 3 ? String(localized: "3 worlds") : String(localized: "4 worlds"),
                                      displayPrice: price, price: 0, term: .once, owned: owned)
        }
        return everyWorldOffer + each
    }

    /// First in the list, and left out for someone who already has each pack on its own.
    private var everyWorldOffer: [SuiteShowcaseOffer] {
        let owned = packs.everythingUnlocked
        guard !packs.hasEveryPackSeparately, let listed = price(WorldAccess.everyWorldProductID, list: "$5.99") ?? (owned ? "" : nil) else { return [] }
        let count = WorldPack.allCases.reduce(0) { $0 + $1.worlds.count }
        return [SuiteShowcaseOffer(id: WorldAccess.everyWorldProductID, name: String(localized: "Every World"),
                                   detail: String(localized: "\(count) worlds, later ones too"), displayPrice: listed, price: 0, term: .once, owned: owned)]
    }

    private func price(for pack: WorldPack) -> String? { price(pack.productID, list: "$1.99") }

    private func price(_ productID: String, list: String) -> String? {
        #if DEBUG
        // UI-test mode has no App Store: the free app sells everything at the list price.
        if UITestMode.isActive { return list }
        #endif
        return packs.prices[productID]
    }

    var busy: Bool { packs.isWorking }
    var message: String? { packs.message }
    func load() async {
        await packs.refresh()
        await PlayerWonAccess.shared.refresh()
    }
    func buy(_ id: String) async -> SuiteShowcaseOutcome {
        let before = packs.message
        if id == WorldAccess.everyWorldProductID {
            await packs.buyEveryWorld()
            if packs.ownsEveryWorld { return .bought }
            return packs.message == before ? .cancelled : .failed
        }
        guard let pack = WorldPack.pack(forProductID: id) else { return .failed }
        await packs.buy(pack)
        if packs.ownedPacks.contains(pack) { return .bought }
        return packs.message == before ? .cancelled : .failed
    }
    func restore() async { await packs.restore() }
}
