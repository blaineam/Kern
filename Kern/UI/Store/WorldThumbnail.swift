//
//  WorldThumbnail.swift
//  Kern
//
//  A still frame of a world's real scenery for the packs screen, drawn once
//  by the same renderer the game uses (no timeline, no particles in motion),
//  so seventeen of them cost a single draw each.
//

import KernCore
import SwiftUI

struct WorldThumbnail: View {
    let world: World
    var locked = false
    var showsName = true

    private let config: WorldFXConfig
    @State private var fx = FXState()

    /// A fixed instant so every thumbnail is the same calm frame.
    private static let still = Date(timeIntervalSinceReferenceDate: 600)

    init(world: World, locked: Bool = false, showsName: Bool = true) {
        self.world = world
        self.locked = locked
        self.showsName = showsName
        config = .config(for: world.id)
    }

    var body: some View {
        let snapshot = FXSnapshot(world: world, config: config, state: fx, now: Self.still)
        ZStack {
            world.backgroundGradient
            Canvas { context, size in
                SceneRenderer.draw(snapshot, into: context, size: size)
            }
            if locked { Color.black.opacity(0.28) }
        }
        .aspectRatio(16.0 / 10.0, contentMode: .fit)
        .overlay(alignment: .bottomLeading) {
            if showsName {
                Text(world.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.7), radius: 3)
                    .padding(8)
            }
        }
        .overlay(alignment: .topTrailing) {
            if locked {
                Image(systemName: "lock.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(6)
                    .background(Circle().fill(.black.opacity(0.45)))
                    .padding(6)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(world.displayName)
    }
}
