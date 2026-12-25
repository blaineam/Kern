//
//  WorldPacksSheet.swift
//  Kern
//
//  The one place Kern asks for money: five themed world packs, one free pick,
//  Player Won, restore, and the honest note that all of it is optional.
//  Dressed in Kern's own language: letter tiles, rounded type, and the real
//  scenery of every world, drawn by the game's own renderer.
//

import KernCore
import MillerSuite
import StoreKit
import SwiftUI

struct WorldPacksSheet: View {
    @Binding var isPresented: Bool
    private let store = WorldPackStore.shared
    private let playerWon = PlayerWonAccess.shared

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var period: SuitePeriod = .yearly

    private let ocean = WorldCatalog.ocean

    var body: some View {
        page.onAppear { PlansOffer.center.plansOpened() }
    }

    private var page: some View {
        NavigationStack {
            ZStack {
                backdrop
                ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        hero
                        freeLine
                        if !store.hasClaimedFreePack && !store.everythingUnlocked {
                            freePickBanner
                        }
                        packGrid
                        Text("One purchase per pack, yours on every device signed in to your Apple Account.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.7))
                        playerWonSection.id("playerwon")
                        footer
                    }
                    .padding(.horizontal, sizeClass == .regular ? 32 : 18)
                    .padding(.vertical, 12)
                    .frame(maxWidth: 980)
                    .frame(maxWidth: .infinity)
                }
                .task {
                    // Store-screenshot hook: -KernPacksScrollTo <packrow.N|playerwon>
                    guard let target = UserDefaults.standard.string(forKey: "KernPacksScrollTo") else { return }
                    try? await Task.sleep(for: .seconds(1.5))
                    proxy.scrollTo(target, anchor: .top)
                }
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isPresented = false }.accessibilityIdentifier("packs.done")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .task {
            await store.refresh()
            await playerWon.refresh()
            store.refreshClaim()
        }
        .onAppear {
            if reduceMotion { appeared = true } else { withAnimation(.spring(duration: 0.7, bounce: 0.3)) { appeared = true } }
        }
    }

    // MARK: Backdrop and hero

    private var backdrop: some View {
        ZStack {
            ocean.backgroundGradient
            RadialGradient(colors: [ocean.accent.opacity(0.22), .clear], center: .top, startRadius: 10, endRadius: 420)
        }
        .ignoresSafeArea()
    }

    /// K-E-R-N on four raised tiles, the same face and ink as the game's own.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                ForEach(Array("KERN".enumerated()), id: \.offset) { index, letter in
                    Text(verbatim: String(letter))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(ocean.tileInk)
                        .frame(width: 46, height: 46)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(ocean.tileFace))
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 4)
                        .offset(y: appeared ? 0 : 18)
                        .opacity(appeared ? 1 : 0)
                        .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.35).delay(Double(index) * 0.07), value: appeared)
                }
            }
            .accessibilityHidden(true)
            Text("World Packs")
                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("packs.title")
            Text("Worlds are scenery and music. Every mode, every puzzle and the daily leaderboard stay free in every world.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    private var freeLine: some View {
        let names = WorldAccess.freeWorlds.map { WorldCatalog.world(for: $0).displayName }
            .formatted(.list(type: .and))
        return VStack(alignment: .leading, spacing: 10) {
            Label("Always free: \(names)", systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
            HStack(spacing: 10) {
                ForEach(WorldAccess.freeWorlds, id: \.self) { id in
                    WorldThumbnail(world: WorldCatalog.world(for: id), showsName: false)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("packs.freeWorlds")
    }

    private var freePickBanner: some View {
        Label("Choose one pack free. It's yours to keep.", systemImage: "gift.fill")
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Capsule(style: .continuous).fill(ocean.accent.opacity(0.28)))
            .overlay(Capsule(style: .continuous).strokeBorder(ocean.accent.opacity(0.7), lineWidth: 1))
            .accessibilityIdentifier("packs.freePickBanner")
    }

    // MARK: Packs

    /// Rows built by hand rather than a lazy grid, so the screenshot scroll hook can always find a pack.
    private var packGrid: some View {
        let perRow = sizeClass == .regular ? 2 : 1
        let packs = WorldPack.allCases
        return VStack(spacing: 16) {
            ForEach(Array(stride(from: 0, to: packs.count, by: perRow)), id: \.self) { start in
                HStack(alignment: .top, spacing: 16) {
                    ForEach(packs[start..<min(start + perRow, packs.count)]) { pack in
                        packRow(pack)
                    }
                    if start + perRow > packs.count { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
                .id("packrow.\(start)")
            }
        }
    }

    @ViewBuilder
    private func packRow(_ pack: WorldPack) -> some View {
        let owned = store.isUnlocked(pack)
        let worlds = pack.worlds.map { WorldCatalog.world(for: $0) }
        let accent = worlds.first?.accent ?? .accentColor
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: pack.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(accent.opacity(0.2)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.displayName)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(.white)
                    Text("\(worlds.count) worlds")
                        .font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            if let first = worlds.first {
                WorldThumbnail(world: first, locked: !owned)
            }
            if worlds.count > 1 {
                HStack(spacing: 10) {
                    ForEach(worlds.dropFirst(), id: \.id) { world in
                        WorldThumbnail(world: world, locked: !owned)
                    }
                }
            }
            packAction(pack)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.black.opacity(0.28)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .strokeBorder(accent.opacity(owned ? 0.8 : 0.3), lineWidth: owned ? 1.5 : 1))
        .frame(maxWidth: .infinity)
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
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { unlockButton(pack); takeFreeButton(pack) }
                VStack(spacing: 10) { unlockButton(pack); takeFreeButton(pack) }
            }
        }
    }

    private func unlockButton(_ pack: WorldPack) -> some View {
        Button {
            Task { await store.buy(pack) }
        } label: {
            Text(buyTitle(pack)).font(.system(.body, design: .rounded).weight(.bold)).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(ocean.accent)
        .disabled(store.isWorking || store.prices[pack] == nil)
        .accessibilityIdentifier("packs.buy.\(pack.rawValue)")
    }

    @ViewBuilder
    private func takeFreeButton(_ pack: WorldPack) -> some View {
        if !store.hasClaimedFreePack {
            Button { store.claimFree(pack) } label: {
                Text("Take free").font(.system(.body, design: .rounded).weight(.semibold)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(.white)
            .accessibilityIdentifier("packs.claim.\(pack.rawValue)")
        }
    }

    private func buyTitle(_ pack: WorldPack) -> String {
        if let price = store.prices[pack] { return String(localized: "Unlock for \(price)") }
        return String(localized: "Unlock")
    }

    // MARK: Player Won

    @ViewBuilder
    private var playerWonSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Player Won", systemImage: "sparkles")
                .font(.system(.title2, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
            Text("Player Won unlocks every world pack here, and the paid extras in the other Player Won games, while you subscribe.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.85))
            if playerWon.isActive {
                Label("Player Won is active. Every pack is unlocked.", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                    .accessibilityIdentifier("packs.playerWonActive")
                if playerWon.suggestsRefresh {
                    Text("Open the app where you subscribed to refresh it, or subscribe here.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
            } else if !playerWon.products.isEmpty {
                Picker("", selection: $period) {
                    Text("Monthly").tag(SuitePeriod.monthly)
                    Text("Yearly").tag(SuitePeriod.yearly)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("packs.period")
                ForEach(tiers, id: \.self) { tier in planCard(tier) }
                lifetimeCard
                Text(LocalizedStringKey(SuiteCopy.subscriptionOnly))
                    .font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(
            LinearGradient(colors: [Color(hex: 0x2B1B44), Color(hex: 0x1B3C7A)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 1))
        .accessibilityIdentifier("packs.playerWon")
    }

    /// The tiers StoreKit actually returned, cheapest first.
    private var tiers: [SuiteTier] {
        Array(Set(playerWon.products.compactMap { SuiteProductID.parse($0.id)?.tier })).sorted()
    }

    private func product(_ tier: SuiteTier, _ period: SuitePeriod) -> Product? {
        playerWon.products.first { SuiteProductID.parse($0.id).map { $0.tier == tier && $0.period == period } ?? false }
    }

    /// Whole-percent saving of the yearly price over twelve months, from the real StoreKit prices.
    private func savings(_ tier: SuiteTier) -> Int? {
        guard let monthly = product(tier, .monthly)?.price, let yearly = product(tier, .yearly)?.price, monthly > 0 else { return nil }
        let saved = (1 - yearly / (monthly * 12)) * 100
        let percent = NSDecimalNumber(decimal: saved).intValue
        return percent > 0 ? percent : nil
    }

    private func trialDays(_ product: Product) -> Int? {
        guard let offer = product.subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        let p = offer.period
        switch p.unit {
        case .day: return p.value
        case .week: return p.value * 7
        default: return nil
        }
    }

    private func billingDisclosure(_ product: Product) -> String {
        let per = product.subscription?.subscriptionPeriod.unit == .year ? String(localized: "per year") : String(localized: "per month")
        if let days = trialDays(product) {
            return String(localized: "\(days)-day free trial, then \(product.displayPrice) \(per). Renews automatically until you cancel in your Apple Account settings.")
        }
        return String(localized: "\(product.displayPrice) \(per). Renews automatically until you cancel in your Apple Account settings.")
    }

    @ViewBuilder
    private func planCard(_ tier: SuiteTier) -> some View {
        if let product = product(tier, period) {
            let name = tier == .ultimate ? String(localized: "Ultimate") : String(localized: "Player Won")
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name).font(.system(.headline, design: .rounded).weight(.bold)).foregroundStyle(.white)
                    Spacer(minLength: 8)
                    if period == .yearly, let percent = savings(tier) {
                        Text("Save \(percent)%")
                            .font(.system(.caption, design: .rounded).weight(.heavy))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(ocean.accent))
                            .foregroundStyle(ocean.tileInk)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(product.displayPrice)
                        .font(.system(.title, design: .rounded).weight(.heavy))
                        .foregroundStyle(.white)
                    Text(period == .yearly ? "per year" : "per month")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                }
                if period == .yearly, let days = trialDays(product) {
                    Text("\(days)-day free trial")
                        .font(.footnote.weight(.semibold)).foregroundStyle(ocean.accent)
                }
                Button {
                    Task { await playerWon.buy(product) }
                } label: {
                    Text("Subscribe").font(.system(.body, design: .rounded).weight(.bold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.white.opacity(0.25))
                .disabled(playerWon.isWorking)
                .accessibilityIdentifier("packs.sub.\(product.id)")
                .accessibilityLabel(productTitle(product))
                // App Review 3.1.2(c): trial length, the price billed after it and automatic renewal, beside the button.
                Text(billingDisclosure(product))
                    .font(.footnote).foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("packs.billing.\(product.id)")
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.black.opacity(0.28)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .accessibilityElement(children: .contain)
        }
    }

    /// Ultimate Lifetime: one payment, no subscription. Shown only once the store returns the product.
    @ViewBuilder
    private var lifetimeCard: some View {
        if let product = playerWon.lifetimeProduct {
            VStack(alignment: .leading, spacing: 10) {
                Text("Ultimate Lifetime").font(.system(.headline, design: .rounded).weight(.bold)).foregroundStyle(.white)
                Text("One payment. Every app and game, for good.")
                    .font(.subheadline).foregroundStyle(ocean.accent)
                Text(LocalizedStringKey(SuiteCopy.lifetimeNote))
                    .font(.footnote).foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await playerWon.buy(product) }
                } label: {
                    Text("Buy for \(product.displayPrice)").font(.system(.body, design: .rounded).weight(.bold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.white.opacity(0.25))
                .disabled(playerWon.isWorking)
                .accessibilityIdentifier("packs.lifetime.\(product.id)")
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.black.opacity(0.28)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .accessibilityElement(children: .contain)
        }
    }

    private func productTitle(_ product: Product) -> String {
        let tier = SuiteProductID.parse(product.id)?.tier
        let name = tier == .ultimate ? String(localized: "Ultimate") : String(localized: "Player Won")
        switch product.subscription?.subscriptionPeriod.unit {
        case .year: return String(localized: "\(name), \(product.displayPrice) a year")
        default: return String(localized: "\(name), \(product.displayPrice) a month")
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 12) {
            Button("Restore Purchases") {
                Task { await store.restore(); await playerWon.restore() }
            }
            .frame(maxWidth: .infinity)
            .disabled(store.isWorking || playerWon.isWorking)
            .accessibilityIdentifier("packs.restore")
            if SuiteOfferCode.isSupported {
                // Apple's own sheet: how a gifted offer code is claimed.
                Button { Task { await SuiteOfferCode.present() } } label: { Label("Redeem offer code", systemImage: "gift") }
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("packs.redeem")
            }
            if let message = store.message ?? playerWon.message {
                Text(message).font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
            Text(LocalizedStringKey(SuiteCopy.supportNote))
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
                .accessibilityIdentifier(SuiteCopy.accessibilityID)
            // Apple 3.1.2: subscriptions need Terms of Use (EULA) and Privacy Policy links in the app.
            HStack(spacing: 16) {
                Link("Terms of Use", destination: Self.termsURL)
                    .accessibilityIdentifier("packs.terms")
                Link("Privacy Policy", destination: Self.privacyURL)
                    .accessibilityIdentifier("packs.privacy")
            }
            .font(.footnote.weight(.semibold))
            .frame(maxWidth: .infinity)
        }
    }

    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    private static let privacyURL = URL(string: "https://wemiller.com/privacy/")!
}
