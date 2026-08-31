import Foundation
import KernCore
import os
import SwiftUI

/// A world's built scenery: stylized flat-silhouette landscape geometry in
/// three depth groups, plus soft glows. Everything is parametric `Path`
/// data derived from the world palette — no assets — and near-static:
/// only parallax offsets and glow pulses animate at draw time.
struct WorldScenery: Sendable {
    /// One filled silhouette layer. Bands that belong to the same depth
    /// plane share `parallax`/`phase` so they drift as one.
    struct Band: Sendable {
        var path: Path
        var color: Color
        var alpha: Double
        var parallax: Double = 0
        var phase: Double = 0
        var eoFill: Bool = false
    }

    /// A soft radial light: sun, moon, lamp, lit window, pumpkin candle.
    struct Glow: Sendable {
        var center: CGPoint
        var radius: Double
        var color: Color
        var alpha: Double
        var pulse: Double = 0
        var rate: Double = 1
        var phase: Double = 0
    }

    var farGlows: [Glow] = []
    var far: [Band] = []
    var mid: [Band] = []
    var near: [Band] = []
    var nearGlows: [Glow] = []
}

/// Scenery is a pure function of (world, size), so it is built once per
/// combination and memoized behind a lock — the per-frame cost is one
/// dictionary lookup.
enum SceneryCache {
    private struct Key: Hashable, Sendable {
        let id: WorldID
        let w: Int
        let h: Int
    }

    private static let store = OSAllocatedUnfairLock<[Key: WorldScenery]>(initialState: [:])

    static func scenery(for world: World, size: CGSize) -> WorldScenery {
        let key = Key(id: world.id, w: Int(size.width.rounded()), h: Int(size.height.rounded()))
        if let cached = store.withLock({ $0[key] }) { return cached }
        let built = SceneryBuilders.build(world: world,
                                          size: CGSize(width: Double(key.w), height: Double(key.h)))
        store.withLock { cache in
            if cache.count > 10 { cache.removeAll(keepingCapacity: true) }
            cache[key] = built
        }
        return built
    }
}

/// Draws the cached scenery, animating only parallax drift and glow pulses,
/// then layers the few per-world dynamic touches (kelp sway, drifting fish,
/// heat shimmer) that want live geometry. Reduce Motion freezes parallax
/// and sway but keeps the whole scene standing.
enum SceneryRenderer {
    static func draw(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize) {
        let scenery = SceneryCache.scenery(for: snap.world, size: size)
        drawGlows(scenery.farGlows, snap, context)
        drawBands(scenery.far, snap, context)
        switch snap.world.id {   // between far and mid: distant life
        case .ocean: drawDriftingFish(snap, context, size)
        default: break
        }
        drawBands(scenery.mid, snap, context)
        switch snap.world.id {   // between mid and near: horizon air
        case .desert: drawHeatShimmer(snap, context, size)
        case .summer: drawWaterSparkle(snap, context, size)
        default: break
        }
        drawBands(scenery.near, snap, context)
        switch snap.world.id {   // rooted in the foreground
        case .ocean: drawKelp(snap, context, size)
        default: break
        }
        drawGlows(scenery.nearGlows, snap, context)
    }

    // MARK: Cached geometry

    private static func drawBands(_ bands: [WorldScenery.Band], _ snap: FXSnapshot, _ context: GraphicsContext) {
        for band in bands {
            var c = context
            if band.parallax > 0, !snap.calm {
                c.translateBy(x: sin(snap.rawTime * 0.16 + band.phase) * band.parallax, y: 0)
            }
            c.fill(band.path, with: .color(band.color.opacity(band.alpha)),
                   style: FillStyle(eoFill: band.eoFill, antialiased: true))
        }
    }

    private static func drawGlows(_ glows: [WorldScenery.Glow], _ snap: FXSnapshot, _ context: GraphicsContext) {
        guard !glows.isEmpty else { return }
        var g = context
        g.blendMode = .plusLighter
        for glow in glows {
            let pulse = glow.pulse * (snap.calm ? 0.4 : 1)
            let rate = glow.rate * (snap.calm ? 0.5 : 1)
            let alpha = glow.alpha * (1 + pulse * sin(snap.rawTime * rate + glow.phase))
            guard alpha > 0.004 else { continue }
            g.fill(Path(ellipseIn: CGRect(x: glow.center.x - glow.radius,
                                          y: glow.center.y - glow.radius,
                                          width: glow.radius * 2, height: glow.radius * 2)),
                   with: .radialGradient(
                    Gradient(colors: [glow.color.opacity(alpha), glow.color.opacity(0)]),
                    center: glow.center, startRadius: 0, endRadius: glow.radius))
        }
    }

    // MARK: Ocean dynamics — kelp fronds and distant fish

    private static func drawKelp(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let anchors: [(x: Double, height: Double)] = [
            (0.12, 0.15), (0.155, 0.21), (0.20, 0.12),
            (0.56, 0.09), (0.82, 0.13), (0.875, 0.18),
        ]
        var path = Path()
        for (index, anchor) in anchors.enumerated() {
            let tr = FXTraits(index: index, seed: 0x0CEA_4E19)
            var joint = CGPoint(x: anchor.x * w, y: (0.965 - 0.012 * tr.b) * h)
            var angle = -Double.pi / 2 + (tr.a - 0.5) * 0.22
            let segments = 4
            let segmentLength = anchor.height * h / Double(segments)
            for segment in 0..<segments {
                if !snap.calm {
                    let flex = Double(segment + 1) / Double(segments)
                    angle += sin(snap.rawTime * (0.45 + 0.3 * tr.f) + tr.d * 6.28 + Double(segment) * 0.8)
                        * (0.05 + 0.03 * tr.c) * flex
                }
                let next = CGPoint(x: joint.x + cos(angle) * segmentLength,
                                   y: joint.y + sin(angle) * segmentLength)
                let width = (5.6 - Double(segment) * 1.15) * (0.7 + 0.5 * tr.e)
                FXShapes.thinLimb(into: &path, from: joint, to: next, width: width)
                joint = next
            }
        }
        let kelp = snap.world.backgroundTop.mix(with: snap.world.tileInk, by: 0.35)
        context.fill(path, with: .color(kelp.opacity(0.8)))
    }

    private static func drawDriftingFish(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        guard !snap.calm else { return }
        let w = Double(size.width)
        let h = Double(size.height)
        let cycleLength = 16.0
        for lane in 0..<2 {
            let k = (snap.rawTime + Double(lane) * 7.3) / cycleLength
            let slot = UInt64(k.rounded(.down)) &+ UInt64(lane) &* 613
            let phase = FXMath.fract(k)
            guard phase < 0.55 else { continue }
            let progress = phase / 0.55
            let tr = FXTraits(index: lane, seed: 0xF15_C001 &+ slot &* 0x9E37)
            let direction: Double = tr.c > 0.5 ? 1 : -1
            let xUnit = direction > 0 ? progress * 1.24 - 0.12 : 1.12 - progress * 1.24
            let alpha = FXMath.bell(progress) * 0.30
            for f in 0..<3 {
                let ftr = FXTraits(index: f, seed: slot &+ 0xF00D)
                let fishSize = 10 + 5 * ftr.e
                let x = xUnit * w - direction * Double(f) * 20
                let y = (0.76 + 0.06 * tr.b) * h + Double(f) * 9 * (ftr.a - 0.5)
                    + sin(progress * 9 + ftr.d * 6.28) * 4
                FXShapes.draw(FXShapes.fish, in: context, at: CGPoint(x: x, y: y),
                              width: fishSize * 2.1 * direction, height: fishSize, rotation: 0,
                              color: snap.world.backgroundTop, alpha: alpha)
            }
        }
    }

    // MARK: Summer dynamics — sun glints skating along the waterline

    private static func drawWaterSparkle(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        guard !snap.calm else { return }
        let w = Double(size.width)
        let h = Double(size.height)
        let glint = snap.world.tileFace.mix(with: snap.world.accent, by: 0.45)
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<14 {
            let tr = FXTraits(index: i, seed: 0x5EA_5EA)
            let x = FXMath.fract(tr.a + snap.rawTime * 0.008 * (0.5 + tr.c)) * w
            let y = (0.725 + 0.13 * tr.b * tr.b) * h
            let shimmer = sin(snap.rawTime * (1.4 + 1.6 * tr.d) + tr.f * 6.28)
            let alpha = (0.05 + 0.10 * max(0, shimmer)) * (0.4 + 0.6 * tr.e)
            FXShapes.streak(g, from: CGPoint(x: x - 4 - 5 * tr.e, y: y),
                            to: CGPoint(x: x + 4 + 5 * tr.e, y: y),
                            width: 1.1, color: glint, alpha: alpha)
        }
    }

    // MARK: Desert dynamics — heat shimmer at the horizon

    private static func drawHeatShimmer(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        guard !snap.calm else { return }
        let w = Double(size.width)
        let h = Double(size.height)
        let warm = snap.world.tileFace.mix(with: snap.world.accent, by: 0.4)
        var g = context
        g.blendMode = .plusLighter
        for row in 0..<3 {
            let y = (0.735 + Double(row) * 0.013) * h
            for s in 0..<9 {
                let x0 = (0.04 + Double(s) * 0.105) * w
                    + sin(snap.rawTime * 1.6 + Double(s) * 1.3 + Double(row) * 2.1) * 4
                let wobble = sin(snap.rawTime * 2.2 + Double(s) * 0.9 + Double(row)) * 1.2
                FXShapes.streak(g, from: CGPoint(x: x0, y: y + wobble),
                                to: CGPoint(x: x0 + 0.055 * w, y: y - wobble),
                                width: 1,
                                color: warm,
                                alpha: 0.045 + 0.02 * sin(snap.rawTime * 1.1 + Double(s)))
            }
        }
    }
}
