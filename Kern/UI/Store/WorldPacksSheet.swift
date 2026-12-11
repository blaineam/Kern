//
//  WorldPacksSheet.swift
//  Kern
//
//  The one place Kern asks for money: five themed world packs, one free pick,
//  Player Won, restore, and the honest note that all of it is optional.
//

import KernCore
import MillerSuite
import StoreKit
import SwiftUI

struct WorldPacksSheet: View {
    @Binding var isPresented: Bool
    private let store = WorldPackStore.shared
    private let playerWon = PlayerWonAccess.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("World Packs")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier("packs.title")
                    Text("Worlds are scenery and music. Every mode, every puzzle and the daily leaderboard stay free in every world.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    freeLine
                    if !store.hasClaimedFreePack && !store.everythingUnlocked {
                        Label("Choose one pack free. It's yours to keep.", systemImage: "gift")
                            .font(.headline)
                            .foregroundStyle(.tint)
                            .accessibilityIdentifier("packs.freePickBanner")
                    }
                    ForEach(WorldPack.allCases) { pack in packRow(pack) }
                    Text("One purchase per pack, yours on every device signed in to your Apple Account.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Divider()
                    playerWonSection
                    Button("Restore Purchases") {
                        Task { await store.restore(); await playerWon.restore() }
                    }
                    .frame(maxWidth: .infinity)
                    .disabled(store.isWorking || playerWon.isWorking)
                    .accessibilityIdentifier("packs.restore")
                    if let message = store.message ?? playerWon.message {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                    Text(LocalizedStringKey(SuiteCopy.supportNote))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier(SuiteCopy.accessibilityID)
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isPresented = false }.accessibilityIdentifier("packs.done")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
        .task {
            await store.refresh()
            await playerWon.refresh()
            store.refreshClaim()
        }
    }

    private var freeLine: some View {
        let names = WorldAccess.freeWorlds.map { WorldCatalog.world(for: $0).displayName }
            .formatted(.list(type: .and))
        return Label("Always free: \(names)", systemImage: "checkmark.seal")
            .font(.subheadline)
            .accessibilityIdentifier("packs.freeWorlds")
    }

    @ViewBuilder
    private func packRow(_ pack: WorldPack) -> some View {
        let names = pack.worlds.map { WorldCatalog.world(for: $0).displayName }.formatted(.list(type: .and))
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: pack.symbol).font(.title2).frame(width: 34).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(pack.displayName).font(.headline)
                Text(names).font(.subheadline).foregroundStyle(.secondary)
                packAction(pack)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("packs.row.\(pack.rawValue)")
    }

    @ViewBuilder
    private func packAction(_ pack: WorldPack) -> some View {
        if store.claimedPack == pack {
            Label("Your free pack", systemImage: "gift.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                .accessibilityIdentifier("packs.claimed.\(pack.rawValue)")
        } else if store.isUnlocked(pack) {
            Label("Unlocked", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                .accessibilityIdentifier("packs.unlocked.\(pack.rawValue)")
        } else {
            HStack(spacing: 10) {
                Button {
                    Task { await store.buy(pack) }
                } label: {
                    Text(buyTitle(pack))
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isWorking || store.prices[pack] == nil)
                .accessibilityIdentifier("packs.buy.\(pack.rawValue)")
                if !store.hasClaimedFreePack {
                    Button("Take free") { store.claimFree(pack) }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("packs.claim.\(pack.rawValue)")
                }
            }
        }
    }

    private func buyTitle(_ pack: WorldPack) -> String {
        if let price = store.prices[pack] { return String(localized: "Unlock for \(price)") }
        return String(localized: "Unlock")
    }

    // MARK: Player Won

    @ViewBuilder
    private var playerWonSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Player Won").font(.title3.bold())
            Text("Player Won unlocks every world pack here, and the paid extras in the other Player Won games, while you subscribe.")
                .font(.subheadline).foregroundStyle(.secondary)
            if playerWon.isActive {
                Label("Player Won is active. Every pack is unlocked.", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                    .accessibilityIdentifier("packs.playerWonActive")
                if playerWon.suggestsRefresh {
                    Text("Open the app where you subscribed to refresh it, or subscribe here.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                ForEach(playerWon.products, id: \.id) { product in
                    Button {
                        Task { await playerWon.buy(product) }
                    } label: {
                        Text(productTitle(product)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(playerWon.isWorking)
                    .accessibilityIdentifier("packs.sub.\(product.id)")
                }
                Text(LocalizedStringKey(SuiteCopy.subscriptionOnly))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("packs.playerWon")
    }

    private func productTitle(_ product: Product) -> String {
        let tier = SuiteProductID.parse(product.id)?.tier
        let name = tier == .ultimate ? String(localized: "Ultimate") : String(localized: "Player Won")
        switch product.subscription?.subscriptionPeriod.unit {
        case .year: return String(localized: "\(name), \(product.displayPrice) a year")
        default: return String(localized: "\(name), \(product.displayPrice) a month")
        }
    }
}
