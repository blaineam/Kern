//
//  PaywallContent.swift
//  Kern
//
//  What Kern's paywall shows. Buying stays in the app's own store.
//

import SwiftUI
import MillerSuite

extension SuiteShowcaseStyle {
    static let kern = SuiteShowcaseStyle(always: .dark, SuiteTheme(background: ["#0B0D22", "#1A1440"], surface: "#211B50", surfaceStroke: "#403B68", accent: ["#C23A4E", "#7A35C8"],
                                  textPrimary: "#ffffff", textSecondary: "#C6C3E8", titleDesign: .standard))
}

extension SuiteShowcaseContent {
    /// - Parameters:
    ///   - thanks: takes the place of the "free for everyone" line, for example for someone who bought the app before it went free.
    ///   - freePick: only for an app that gives one pack away, and only until it is used.
    ///   - everyWorld: false for someone who already has each pack on its own, so the unlock has nothing to open today.
    @MainActor static func kern(thanks: String? = nil, freePick: FreePick? = nil, everyWorld: Bool = true) -> SuiteShowcaseContent {
        func picture(_ name: String, from: CGFloat = 520) -> AnyViewBox { AnyViewBox(PaywallPicture(narrow: "Paywall-\(name)", wide: "Paywall-\(name)-wide", from: from)) }
        func pack(_ id: String, _ title: String, _ picture: String) -> Pack { Pack(productID: id, title: title, art: AnyViewBox(SuiteFill(Image("Paywall-\(picture)")))) }
        // One payment for this game alone, above the packs and well above the plans for every game (owner, 2026-12-31).
        let unlock: [Section] = everyWorld ? [
            .card(.init(title: String(localized: "Every World"),
                        detail: String(localized: "All five packs, and every world added later. One payment."),
                        prices: [.init(WorldAccess.everyWorldProductID)], artHeight: 210, art: picture("everyworld"))),
        ] : []
        let packs: [Section] = [
            .card(.init(title: String(localized: "Winter"),
                        detail: String(localized: "Snowfall, frosted pines and a midnight sky."), prices: [.init("com.blainemiller.Kern.pack.winter")],
                        artHeight: 210, art: picture("winter"))),
            .grid(title: String(localized: "Pick a pack"), detail: String(localized: "Each one changes the scenery and the music, never the rules."), packs: [
                pack("com.blainemiller.Kern.pack.brightdays", String(localized: "Bright Days"), "pack-brightdays"),
                pack("com.blainemiller.Kern.pack.fall", String(localized: "Fall"), "pack-fall"),
                pack("com.blainemiller.Kern.pack.openair", String(localized: "Open Air"), "pack-openair"),
                pack("com.blainemiller.Kern.pack.study", String(localized: "The Study"), "pack-study")
            ]),
        ]
        return SuiteShowcaseContent(
            appName: "Kern",
            headline: String(localized: "New worlds\nto spell in"),
            subheadline: String(localized: "Fresh scenery and music for all three games. The score stays fair."),
            hero: picture("hero"),
            sections: unlock + packs,
            featured: [WorldAccess.everyWorldProductID, "com.blainemiller.Kern.pack.winter", "com.blainemiller.Kern.pack.brightdays", "com.blainemiller.Kern.pack.fall"],
            // While the free pick is unused a pack is selected, so "Keep Winter free" is in view before anything is paid.
            preselected: freePick == nil && everyWorld ? WorldAccess.everyWorldProductID : "com.blainemiller.Kern.pack.winter",
            bundlesTitle: String(localized: "Or unlock every game I make"),
            bundles: [
                .init(tier: .playerWon, title: String(localized: "Player Won"), detail: String(localized: "Kern and every game."),
                      art: AnyViewBox(PaywallBundles.wall(.playerWon, own: "com.blainemiller.Kern", colors: [Color(red: 1.000, green: 0.357, blue: 0.553), Color(red: 0.478, green: 0.169, blue: 0.878)]))),
                .init(tier: .ultimate, title: String(localized: "Ultimate"), detail: String(localized: "Every app and every game."),
                      art: AnyViewBox(PaywallBundles.wall(.ultimate, own: "com.blainemiller.Kern", colors: [Color(red: 0.247, green: 0.420, blue: 1.000), Color(red: 0.627, green: 0.169, blue: 0.878)]))),
            ],
            freeNote: thanks ?? String(localized: "Free for everyone: every puzzle and mode, the daily board, and three worlds."),
            freePick: freePick,
            termsURL: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!,
            privacyURL: URL(string: "https://wemiller.com/privacy/")!)
    }
}
