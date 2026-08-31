import Foundation
import KernCore
import SwiftUI

/// Per-world tuning for the living background: which ambient vocabulary the
/// particle field speaks, its density and motion, the extra set dressing
/// (light rays, fireflies, the press bar…), and how long the world's rare
/// signature set piece plays. Colors are never stored here — every tint is
/// derived from the `World` palette at draw time, so the scene can never
/// drift off-palette.
struct WorldFXConfig: Equatable, Sendable {
    /// The shape language of the ambient field. Bursts reuse the same
    /// vocabulary so flourishes read as *this world* celebrating.
    enum Vocabulary: Equatable, Sendable {
        case bubbles        // ocean: rising rings
        case motes          // sunset: warm drifting dust
        case leaves         // forest: falling simple leaves
        case sandStreaks    // desert: wind-blown horizontal grains
        case dustShafts     // library: slow dust, brighter inside light shafts
        case pollen         // park: rising pollen + falling petals
        case flowStreaks    // river: one-direction current streaks
        case inkFlecks      // printshop: tiny paper-and-ink specks
        case mapleLeaves    // autumn: larger lobed leaves
        case fogWisps       // halloween: big soft drifting blobs
        case wheatGrains    // harvest: golden swaying grains
        case snow           // snowfall: varied flakes, gentle sway
        case starTwinkles   // midnight: fixed twinkling stars
    }

    /// Ambient set dressing layered around the field.
    enum Extra: Equatable, Sendable {
        case lightRays          // ocean: slow god rays from the surface
        case colorBreathing     // sunset: the sky inhales and exhales
        case fireflies          // forest, summer: rare waking glows
        case lightShafts        // library: two warm window shafts
        case pressBar           // printshop: rhythmic press sweep
        case bats               // halloween: occasional crossing silhouettes
        case distantFireworks   // midnight, fourth of july: far-off blooms
        case crossingBird       // winter: a lone accent bird crosses now and then
        case rainShowers        // spring: passing showers that come and go
    }

    var vocabulary: Vocabulary
    var extras: [Extra]
    /// Particles at rest (energy 0, motion allowed). Streak energy raises it
    /// up to 1.5×; the global live cap in the renderer still wins.
    var baseCount: Int
    /// Nominal travel speed in screen-heights (or widths, for horizontal
    /// vocabularies) per warped second.
    var speed: Double
    /// Lateral sway amplitude as a fraction of screen width.
    var sway: Double
    /// Particle size range in points.
    var sizeRange: ClosedRange<Double>
    /// How long the rare-resonance signature set piece plays.
    var signatureDuration: Double

    static func config(for id: WorldID) -> WorldFXConfig {
        switch id {
        case .ocean:
            WorldFXConfig(vocabulary: .bubbles, extras: [.lightRays], baseCount: 34,
                          speed: 0.055, sway: 0.012, sizeRange: 1.6...4.4, signatureDuration: 3.4)
        case .sunset:
            WorldFXConfig(vocabulary: .motes, extras: [.colorBreathing], baseCount: 40,
                          speed: 0.016, sway: 0.020, sizeRange: 1.2...3.0, signatureDuration: 1.8)
        case .forest:
            WorldFXConfig(vocabulary: .leaves, extras: [.fireflies], baseCount: 26,
                          speed: 0.045, sway: 0.030, sizeRange: 4.0...8.0, signatureDuration: 3.6)
        case .desert:
            WorldFXConfig(vocabulary: .sandStreaks, extras: [], baseCount: 44,
                          speed: 0.230, sway: 0.010, sizeRange: 8.0...26.0, signatureDuration: 3.0)
        case .library:
            WorldFXConfig(vocabulary: .dustShafts, extras: [.lightShafts], baseCount: 36,
                          speed: 0.010, sway: 0.012, sizeRange: 1.0...2.4, signatureDuration: 2.6)
        case .park:
            WorldFXConfig(vocabulary: .pollen, extras: [], baseCount: 38,
                          speed: 0.022, sway: 0.026, sizeRange: 1.5...5.0, signatureDuration: 2.4)
        case .river:
            WorldFXConfig(vocabulary: .flowStreaks, extras: [], baseCount: 34,
                          speed: 0.150, sway: 0.010, sizeRange: 10.0...30.0, signatureDuration: 2.2)
        case .printshop:
            WorldFXConfig(vocabulary: .inkFlecks, extras: [.pressBar], baseCount: 26,
                          speed: 0.020, sway: 0.006, sizeRange: 1.0...2.2, signatureDuration: 2.4)
        case .autumn:
            WorldFXConfig(vocabulary: .mapleLeaves, extras: [], baseCount: 28,
                          speed: 0.050, sway: 0.036, sizeRange: 5.0...9.0, signatureDuration: 3.0)
        case .halloween:
            WorldFXConfig(vocabulary: .fogWisps, extras: [.bats], baseCount: 9,
                          speed: 0.014, sway: 0.004, sizeRange: 60.0...140.0, signatureDuration: 3.0)
        case .harvest:
            WorldFXConfig(vocabulary: .wheatGrains, extras: [], baseCount: 36,
                          speed: 0.030, sway: 0.020, sizeRange: 2.0...4.5, signatureDuration: 2.8)
        case .snowfall:
            WorldFXConfig(vocabulary: .snow, extras: [], baseCount: 60,
                          speed: 0.060, sway: 0.020, sizeRange: 1.5...4.0, signatureDuration: 2.4)
        case .midnight:
            WorldFXConfig(vocabulary: .starTwinkles, extras: [.distantFireworks], baseCount: 46,
                          speed: 0.0, sway: 0.0, sizeRange: 0.8...2.2, signatureDuration: 3.4)
        case .winter:
            WorldFXConfig(vocabulary: .snow, extras: [.crossingBird], baseCount: 44,
                          speed: 0.045, sway: 0.025, sizeRange: 1.2...3.6, signatureDuration: 2.4)
        case .spring:
            WorldFXConfig(vocabulary: .pollen, extras: [.rainShowers], baseCount: 46,
                          speed: 0.035, sway: 0.030, sizeRange: 1.5...4.2, signatureDuration: 3.2)
        case .easter:
            WorldFXConfig(vocabulary: .pollen, extras: [], baseCount: 44,
                          speed: 0.028, sway: 0.028, sizeRange: 1.8...4.2, signatureDuration: 2.8)
        case .summer:
            WorldFXConfig(vocabulary: .motes, extras: [.fireflies], baseCount: 38,
                          speed: 0.020, sway: 0.035, sizeRange: 1.5...3.5, signatureDuration: 2.6)
        case .fourthofjuly:
            WorldFXConfig(vocabulary: .starTwinkles, extras: [.distantFireworks], baseCount: 46,
                          speed: 0.0, sway: 0.0, sizeRange: 0.9...2.4, signatureDuration: 3.6)
        }
    }
}
