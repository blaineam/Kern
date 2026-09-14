import Foundation
import KernCore
import SwiftUI

/// The eighteen rare-resonance set pieces — each world's signature moment,
/// staged as simple filled-path geometry animated by elapsed time. Skipped
/// entirely under Reduce Motion (state never spawns them there either).
enum SignatureRenderer {
    static func draw(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize) {
        guard !snap.calm, !snap.setPieces.isEmpty else { return }
        let duration = snap.config.signatureDuration
        for piece in snap.setPieces {
            let elapsed = snap.now.timeIntervalSince(piece.start)
            guard elapsed >= 0, elapsed < duration else { continue }
            let progress = elapsed / duration
            switch snap.world.id {
            case .ocean: whaleBack(snap, context, size, progress)
            case .sunset: shootingStar(snap, context, size, progress)
            case .forest: stagWalk(snap, context, size, progress)
            case .desert: dustDevil(snap, context, size, progress, piece.seed)
            case .library: pageFlutter(snap, context, size, progress, piece.seed)
            case .park: petalBurst(snap, context, size, progress, piece.seed)
            case .river: leapingFish(snap, context, size, progress, piece.seed)
            case .printshop: colophonStamp(snap, context, size, progress)
            case .autumn: leafWhirlwind(snap, context, size, progress, piece.seed)
            case .halloween: batFlurry(snap, context, size, progress, piece.seed)
            case .harvest: cornucopiaSpill(snap, context, size, progress, piece.seed)
            case .snowfall: snowGust(snap, context, size, progress, piece.seed)
            case .midnight: firework(snap, context, size, progress, piece.seed)
            case .winter: iceCrystalSweep(snap, context, size, progress, piece.seed)
            case .spring: butterflyFlight(snap, context, size, progress, piece.seed)
            case .easter: bunnyHop(snap, context, size, progress, piece.seed)
            case .summer: dockCannonball(snap, context, size, progress, piece.seed)
            case .fourthofjuly: fireworkVolley(snap, context, size, progress, piece.seed)
            }
        }
    }

    /// Ease in and out at the ends of the piece's life.
    private static func envelope(_ progress: Double, edge: Double = 0.18) -> Double {
        min(FXMath.smoothstep(progress / edge), FXMath.smoothstep((1 - progress) / edge))
    }

    // MARK: Ocean — a whale-back arc glides across the lower third.

    private static func whaleBack(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ p: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let x = FXMath.lerp(-0.22, 1.10, p) * w
        let y = 0.76 * h + sin(p * 2 * .pi * 1.1) * 0.012 * h
        let alpha = envelope(p) * 0.85
        FXShapes.draw(FXShapes.whaleBack, in: context, at: CGPoint(x: x, y: y),
                      width: 0.34 * w, height: 0.085 * h, rotation: 0,
                      color: snap.world.backgroundTop, alpha: alpha)
        FXShapes.streak(context, from: CGPoint(x: x - 0.20 * w, y: y + 0.045 * h),
                        to: CGPoint(x: x + 0.20 * w, y: y + 0.045 * h),
                        width: 1.5, color: snap.world.tileFace, alpha: alpha * 0.18)
    }

    // MARK: Sunset — a shooting star.

    private static func shootingStar(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ p: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let from = CGPoint(x: 0.12 * w, y: 0.16 * h)
        let to = CGPoint(x: 0.84 * w, y: 0.42 * h)
        let head = CGPoint(x: FXMath.lerp(from.x, to.x, p), y: FXMath.lerp(from.y, to.y, p))
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<12 {
            let back = Double(i) / 12 * 0.10
            let tp = max(0, p - back)
            let point = CGPoint(x: FXMath.lerp(from.x, to.x, tp), y: FXMath.lerp(from.y, to.y, tp))
            let alpha = envelope(p, edge: 0.12) * (1 - Double(i) / 12) * 0.5
            FXShapes.dot(g, at: point, radius: 2.4 * (1 - Double(i) / 14),
                         color: snap.world.accent.mix(with: snap.world.tileFace, by: 0.5), alpha: alpha)
        }
        FXShapes.glow(g, at: head, radius: 7, color: snap.world.tileFace, alpha: envelope(p, edge: 0.12))
    }

    // MARK: Forest — a stag silhouette walks a beat.

    private static func stagWalk(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ p: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let stride = p * snap.config.signatureDuration * 2 * .pi * 1.5
        let x = FXMath.lerp(0.14, 0.58, p) * w
        let y = 0.70 * h - abs(sin(stride)) * 0.004 * h
        let s = 0.21 * h
        FXShapes.draw(FXShapes.stag(legSwing: sin(stride)), in: context,
                      at: CGPoint(x: x, y: y), width: s * 1.05, height: s, rotation: 0,
                      color: snap.world.backgroundTop, alpha: envelope(p) * 0.9)
    }

    // MARK: Desert — a dust-devil spiral crosses the flats.

    private static func dustDevil(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                  _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cx = FXMath.lerp(0.34, 0.62, p) * w
        let baseY = 0.80 * h
        let column = 0.34 * h
        let sand = snap.world.accent.mix(with: snap.world.tileFace, by: 0.3)
        for i in 0..<30 {
            let tr = FXTraits(index: i, seed: seed)
            let heightF = FXMath.fract(tr.a + p * 1.3 * (0.7 + 0.6 * tr.c))
            let angle = tr.d * 6.28 + p * snap.config.signatureDuration * (5.5 + 2 * tr.f)
            let radius = (0.014 + 0.075 * heightF) * w
            let point = CGPoint(x: cx + cos(angle) * radius, y: baseY - heightF * column)
            let alpha = envelope(p) * FXMath.edgeFade(heightF, sharpness: 4) * 0.5
            FXShapes.dot(context, at: point, radius: 1.2 + 2 * (1 - heightF), color: sand, alpha: alpha)
        }
    }

    // MARK: Library — pages flutter up.

    private static func pageFlutter(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                    _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        for i in 0..<6 {
            let tr = FXTraits(index: i, seed: seed)
            let local = FXMath.clamp01((p - Double(i) * 0.055) / 0.78)
            guard local > 0, local < 1 else { continue }
            let x = (0.22 + 0.56 * tr.a) * w + sin(local * 3 * .pi + tr.d * 6.28) * 0.05 * w
            let y = 0.76 * h - FXMath.easeOutCubic(local) * 0.48 * h
            let s = (0.045 + 0.02 * tr.e) * w
            FXShapes.draw(FXShapes.page, in: context, at: CGPoint(x: x, y: y),
                          width: s * 1.35, height: s,
                          rotation: sin(local * 4 * .pi + tr.d * 6.28) * 0.5,
                          color: snap.world.tileFace, alpha: FXMath.bell(local) * 0.85)
        }
    }

    // MARK: Park — a burst of petals.

    private static func petalBurst(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                   _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        let center = CGPoint(x: 0.5 * w, y: 0.46 * h)
        for i in 0..<18 {
            let tr = FXTraits(index: i, seed: seed)
            let angle = Double(i) / 18 * 2 * .pi + (tr.a - 0.5) * 0.5
            let reach = FXMath.easeOutCubic(p) * 0.38 * minDim * (0.7 + 0.5 * tr.b)
            let point = CGPoint(x: center.x + cos(angle) * reach,
                                y: center.y + sin(angle) * reach + p * p * 0.14 * h)
            let alpha = pow(1 - p, 1.2) * 0.9
            FXShapes.draw(FXShapes.petal, in: context, at: point,
                          width: 5 + 4 * tr.e, height: (5 + 4 * tr.e) * 1.6,
                          rotation: angle + p * 4 * (tr.d > 0.5 ? 1 : -1),
                          color: snap.world.tileFace.mix(with: snap.world.accent, by: 0.25 + 0.45 * tr.f),
                          alpha: alpha)
        }
    }

    // MARK: River — a leaping fish arc.

    private static func leapingFish(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                    _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let x0 = 0.30 * w
        let x1 = 0.70 * w
        let baseY = 0.66 * h
        let apex = 0.20 * h
        let x = FXMath.lerp(x0, x1, p)
        let y = baseY - 4 * apex * p * (1 - p)
        let rotation = atan2(-4 * apex * (1 - 2 * p), x1 - x0)
        FXShapes.draw(FXShapes.fish, in: context, at: CGPoint(x: x, y: y),
                      width: 0.11 * w, height: 0.05 * w, rotation: rotation,
                      color: snap.world.backgroundTop, alpha: envelope(p, edge: 0.10) * 0.9)
        for edge in [0.0, 1.0] {   // entry and exit splashes
            let splashP = edge == 0 ? p / 0.16 : (p - 0.84) / 0.16
            guard splashP > 0, splashP < 1 else { continue }
            let sx = edge == 0 ? x0 : x1
            for i in 0..<5 {
                let tr = FXTraits(index: i, seed: seed &+ UInt64(edge == 0 ? 1 : 2))
                let point = CGPoint(x: sx + (tr.a - 0.5) * 30,
                                    y: baseY - FXMath.bell(splashP) * (8 + 14 * tr.b))
                FXShapes.dot(context, at: point, radius: 1.5,
                             color: snap.world.tileFace, alpha: FXMath.bell(splashP) * 0.5)
            }
        }
    }

    // MARK: Print Shop — a big colophon stamp thumps in and dries.

    private static func colophonStamp(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ p: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        let center = CGPoint(x: 0.5 * w, y: 0.42 * h)
        let radius = 0.15 * minDim * FXMath.easeOutBack(min(1, p / 0.25))
        guard radius > 0.5 else { return }
        let ink = p < 0.62 ? 0.8 : 0.8 * (1 - (p - 0.62) / 0.38)
        let color = snap.world.accent.opacity(ink)
        let ring = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.stroke(Path(ellipseIn: ring), with: .color(color), lineWidth: radius * 0.13)
        var diamond = Path()
        diamond.move(to: CGPoint(x: center.x, y: center.y - radius * 0.42))
        diamond.addLine(to: CGPoint(x: center.x + radius * 0.42, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x, y: center.y + radius * 0.42))
        diamond.addLine(to: CGPoint(x: center.x - radius * 0.42, y: center.y))
        diamond.closeSubpath()
        context.fill(diamond, with: .color(color))
        var ticks = Path()
        for i in 0..<4 {
            let angle = Double(i) * .pi / 2 + .pi / 4
            FXShapes.thinLimb(into: &ticks,
                              from: CGPoint(x: center.x + cos(angle) * radius * 0.60,
                                            y: center.y + sin(angle) * radius * 0.60),
                              to: CGPoint(x: center.x + cos(angle) * radius * 0.84,
                                          y: center.y + sin(angle) * radius * 0.84),
                              width: radius * 0.09)
        }
        context.fill(ticks, with: .color(color))
        let thump = FXMath.clamp01((p - 0.22) / 0.30)
        if thump > 0, thump < 1 {
            let ripple = radius * (1 + thump * 0.8)
            context.stroke(Path(ellipseIn: CGRect(x: center.x - ripple, y: center.y - ripple,
                                                  width: ripple * 2, height: ripple * 2)),
                           with: .color(snap.world.accent.opacity((1 - thump) * 0.25)), lineWidth: 1.5)
        }
    }

    // MARK: Autumn — a leaf whirlwind.

    private static func leafWhirlwind(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                      _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        let cx = (0.5 + 0.04 * sin(p * 4)) * w
        for i in 0..<22 {
            let tr = FXTraits(index: i, seed: seed)
            let angle = tr.d * 6.28 + p * (6 + 3 * tr.c)
            let radius = (0.05 + 0.24 * p) * minDim * (0.5 + 0.6 * tr.b)
            let point = CGPoint(x: cx + cos(angle) * radius,
                                y: 0.74 * h - p * 0.46 * h + sin(angle) * radius * 0.35)
            FXShapes.draw(FXShapes.mapleLeaf, in: context, at: point,
                          width: 7 + 5 * tr.e, height: 7 + 5 * tr.e,
                          rotation: angle * 1.8,
                          color: snap.world.accent.mix(with: snap.world.backgroundBottom, by: tr.f * 0.5),
                          alpha: FXMath.bell(p) * 0.85)
        }
    }

    // MARK: Halloween — a bat flurry scatters skyward.

    private static func batFlurry(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                  _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        for i in 0..<6 {
            let tr = FXTraits(index: i, seed: seed)
            let direction = (tr.a - 0.5) * 1.7 - Double.pi / 2
            let reach = FXMath.easeOutCubic(p) * (0.42 + 0.30 * tr.b) * h
            let wave = sin(p * 10 + tr.d * 6.28) * 13
            let point = CGPoint(
                x: 0.5 * w + cos(direction) * reach + wave,
                y: 0.62 * h + sin(direction) * reach)
            let flap = sin(p * snap.config.signatureDuration * 9 * 2 + tr.d * 6.28)
            let s = 13 + 9 * tr.e
            let alpha = min(1, p * 6) * (1 - FXMath.smoothstep((p - 0.72) / 0.28)) * 0.92
            FXShapes.draw(FXShapes.bat(flap: flap), in: context, at: point,
                          width: s * 1.7, height: s, rotation: wave * 0.012,
                          color: snap.world.backgroundTop, alpha: alpha)
        }
    }

    // MARK: Harvest — a cornucopia spills golden grain.

    private static func cornucopiaSpill(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                        _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        let horn = CGPoint(x: 0.34 * w, y: 0.56 * h)
        FXShapes.draw(FXShapes.horn, in: context, at: horn,
                      width: 0.24 * minDim, height: 0.16 * minDim, rotation: -0.12,
                      color: snap.world.backgroundTop, alpha: envelope(p) * 0.85)
        let mouth = CGPoint(x: horn.x + 0.115 * minDim, y: horn.y - 0.01 * minDim)
        let gold = snap.world.accent.mix(with: snap.world.tileFace, by: 0.3)
        let duration = snap.config.signatureDuration
        for i in 0..<26 {
            let tr = FXTraits(index: i, seed: seed)
            let emit = tr.a * 0.45
            let local = p - emit
            guard local > 0 else { continue }
            let t = local * duration
            let angle = -0.10 + 0.60 * tr.b
            let speed = (0.16 + 0.14 * tr.c) * minDim
            let point = CGPoint(
                x: mouth.x + cos(angle) * speed * t,
                y: mouth.y + sin(angle) * speed * t + 0.55 * (0.9 * h) * t * t / duration)
            let life = FXMath.clamp01(local / (1 - emit))
            FXShapes.draw(FXShapes.grain, in: context, at: point,
                          width: 2.6 + 1.6 * tr.e, height: (2.6 + 1.6 * tr.e) * 2.2,
                          rotation: angle + t * 3 * (tr.d > 0.5 ? 1 : -1),
                          color: gold, alpha: pow(1 - life, 0.6) * 0.9)
        }
    }

    // MARK: Snowfall — a gust of sparkle sweeps the field.

    private static func snowGust(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                 _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let frontX = FXMath.lerp(-0.12, 1.12, p) * w
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<34 {
            let tr = FXTraits(index: i, seed: seed)
            let x = (tr.a * 1.24 - 0.12) * w
            let activation = FXMath.clamp01(1 - abs(x - frontX) / (0.18 * w))
            guard activation > 0.02 else { continue }
            let y = tr.b * h + sin(p * 8 + tr.d * 6.28) * 10
            let flicker = 0.5 + 0.5 * sin(p * 30 + tr.d * 6.28)
            let alpha = activation * flicker * 0.85
            let tint = tr.f > 0.85 ? snap.world.accent : snap.world.tileFace
            if tr.e > 0.75 {
                FXShapes.draw(FXShapes.sparkle, in: g, at: CGPoint(x: x, y: y),
                              width: 9, height: 9, rotation: tr.d, color: tint, alpha: alpha)
            } else {
                FXShapes.dot(g, at: CGPoint(x: x, y: y), radius: 1.4 + 1.6 * tr.e,
                             color: tint, alpha: alpha)
            }
        }
    }

    // MARK: Midnight — a full firework.

    private static func firework(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                 _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        let tr0 = FXTraits(index: 99, seed: seed)
        let burstPoint = CGPoint(x: (0.40 + 0.20 * tr0.a) * w, y: (0.26 + 0.12 * tr0.b) * h)
        var g = context
        g.blendMode = .plusLighter
        if p < 0.32 {   // launch
            let rise = FXMath.smoothstep(p / 0.32)
            let point = CGPoint(x: burstPoint.x + sin(p * 22) * 3,
                                y: FXMath.lerp(0.88 * h, burstPoint.y, rise))
            for i in 0..<6 {
                let trail = CGPoint(x: point.x, y: point.y + Double(i) * 7)
                FXShapes.dot(g, at: trail, radius: 1.8 - Double(i) * 0.2,
                             color: snap.world.accent, alpha: (1 - Double(i) / 6) * 0.6)
            }
            FXShapes.glow(g, at: point, radius: 4, color: snap.world.tileFace, alpha: 0.9)
        } else {        // bloom
            let bloom = (p - 0.32) / 0.68
            if bloom < 0.18 {
                FXShapes.glow(g, at: burstPoint, radius: 26 * (1 - bloom / 0.18) + 8,
                              color: snap.world.tileFace, alpha: (1 - bloom / 0.18) * 0.8)
            }
            for i in 0..<30 {
                let tr = FXTraits(index: i, seed: seed)
                let angle = tr.a * 2 * .pi
                let reach = FXMath.easeOutCubic(bloom) * 0.27 * minDim * (0.75 + 0.45 * tr.b)
                let point = CGPoint(x: burstPoint.x + cos(angle) * reach,
                                    y: burstPoint.y + sin(angle) * reach + bloom * bloom * 0.10 * h)
                let twinkle = 0.65 + 0.35 * sin(bloom * 40 + tr.d * 6.28)
                let alpha = pow(1 - bloom, 1.6) * twinkle
                FXShapes.dot(g, at: point, radius: 1.4 + 1.2 * tr.c,
                             color: snap.world.accent.mix(with: snap.world.tileFace, by: tr.f * 0.5),
                             alpha: alpha)
            }
        }
    }

    // MARK: Winter — a wind-driven sweep of glassy ice crystals.

    private static func iceCrystalSweep(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                        _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<30 {
            let tr = FXTraits(index: i, seed: seed)
            let travel = FXMath.clamp01(p * 1.35 - tr.a * 0.35)
            guard travel > 0, travel < 1 else { continue }
            let x = (travel * 1.3 - 0.15) * w
            let y = (0.22 + 0.46 * tr.b) * h + travel * 0.07 * h
                + sin(travel * 7 + tr.d * 6.28) * 6
            let alpha = FXMath.bell(travel) * (0.5 + 0.5 * tr.f)
            let tint = snap.world.accent.mix(with: snap.world.tileFace, by: 0.4 + tr.e * 0.4)
            let crystalSize = 5 + 6 * tr.e
            // Glassy shard: a spinning diamond with a wind trail behind it.
            FXShapes.streak(g, from: CGPoint(x: x - 14 - 12 * tr.c, y: y + 2),
                            to: CGPoint(x: x - 2, y: y), width: 1, color: tint, alpha: alpha * 0.4)
            if tr.c > 0.6 {
                FXShapes.draw(FXShapes.sparkle, in: g, at: CGPoint(x: x, y: y),
                              width: crystalSize * 2.2, height: crystalSize * 2.2,
                              rotation: travel * 7 + tr.d, color: tint, alpha: alpha)
            } else {
                FXShapes.draw(FXShapes.grain, in: g, at: CGPoint(x: x, y: y),
                              width: crystalSize * 0.6, height: crystalSize,
                              rotation: 0.785 + travel * 9 * (tr.d > 0.5 ? 1 : -1),
                              color: tint, alpha: alpha)
            }
        }
    }

    // MARK: Spring — a butterfly flutters up a meandering path.

    private static func butterflyFlight(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                        _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let tr = FXTraits(index: 0, seed: seed)
        let mirror: Double = tr.a > 0.5 ? 1 : -1   // enter from either side
        let x0 = mirror > 0 ? 0.14 * w : 0.86 * w
        let x1 = mirror > 0 ? 0.84 * w : 0.16 * w
        let x = FXMath.lerp(x0, x1, p) + sin(p * 5 * .pi + tr.d * 6.28) * 0.04 * w
        let y = FXMath.lerp(0.74 * h, 0.30 * h, FXMath.smoothstep(p))
            + sin(p * 3 * .pi + tr.c * 6.28) * 0.055 * h
        let heading = mirror > 0 ? 0.35 : .pi - 0.35
        let flapScale = 0.25 + 0.75 * abs(cos(p * snap.config.signatureDuration * 2 * .pi * 5 + tr.b * 6.28))
        let alpha = envelope(p, edge: 0.12) * 0.95
        var c = context
        c.translateBy(x: x, y: y)
        c.rotate(by: .radians(heading))
        var wingSpan = c
        wingSpan.scaleBy(x: 1, y: flapScale)
        let wing = snap.world.accent.mix(with: snap.world.tileFace, by: 0.15)
        wingSpan.fill(Path(ellipseIn: CGRect(x: -5.5, y: -16, width: 11, height: 15)),
                      with: .color(wing.opacity(alpha)))
        wingSpan.fill(Path(ellipseIn: CGRect(x: -5.5, y: 1, width: 11, height: 15)),
                      with: .color(wing.opacity(alpha)))
        wingSpan.fill(Path(ellipseIn: CGRect(x: -8.5, y: -12, width: 7, height: 11)),
                      with: .color(wing.opacity(alpha * 0.85)))
        wingSpan.fill(Path(ellipseIn: CGRect(x: -8.5, y: 1, width: 7, height: 11)),
                      with: .color(wing.opacity(alpha * 0.85)))
        c.fill(Path(ellipseIn: CGRect(x: -1.6, y: -5, width: 3.2, height: 10)),
               with: .color(snap.world.tileInk.opacity(alpha * 0.8)))
    }

    // MARK: Easter — a bunny hops across the lower third.

    private static func bunnyHop(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                 _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let tr = FXTraits(index: 0, seed: seed)
        let mirror: Double = tr.a > 0.5 ? 1 : -1
        let x0 = mirror > 0 ? 0.08 * w : 0.92 * w
        let x1 = mirror > 0 ? 0.82 * w : 0.18 * w
        let hop = abs(sin(p * 3 * .pi))
        let x = FXMath.lerp(x0, x1, p)
        let y = 0.86 * h - hop * 0.055 * h
        let squash = 1 - 0.10 * (1 - hop)          // settles a touch on landing
        let lean = -hop * 0.16 * mirror            // noses into the arc mid-hop
        let bunnySize = 0.052 * h
        FXShapes.draw(FXShapes.bunny, in: context, at: CGPoint(x: x, y: y),
                      width: bunnySize * 1.35 * mirror, height: bunnySize * squash,
                      rotation: lean,
                      color: snap.world.tileFace, alpha: envelope(p, edge: 0.10) * 0.95)
        if hop < 0.25 {   // a puff of meadow dust at touchdown
            for puff in 0..<4 {
                let ptr = FXTraits(index: puff, seed: seed &+ 41)
                FXShapes.dot(context,
                             at: CGPoint(x: x - mirror * (6 + 10 * ptr.a),
                                         y: 0.875 * h - 4 * ptr.b),
                             radius: 1.6,
                             color: snap.world.accent,
                             alpha: (1 - hop / 0.25) * 0.3 * envelope(p))
            }
        }
    }

    // MARK: Summer — a cannonball off the dock, rings and spray.

    private static func dockCannonball(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                       _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let splashPoint = CGPoint(x: 0.34 * w, y: 0.77 * h)
        if p < 0.30 {   // the leap: a tucked ball arcs off the dock's end
            let leap = p / 0.30
            let x = FXMath.lerp(0.23 * w, splashPoint.x, leap)
            let y = FXMath.lerp(0.74 * h, splashPoint.y, leap) - 4 * 0.055 * h * leap * (1 - leap)
            FXShapes.dot(context, at: CGPoint(x: x, y: y), radius: 0.014 * h,
                         color: snap.world.backgroundTop, alpha: FXMath.smoothstep(leap * 3) * 0.9)
        } else {        // rings widen while the spray fountains and falls
            let after = (p - 0.30) / 0.70
            for ring in 0..<3 {
                let ringP = FXMath.clamp01(after * 1.6 - Double(ring) * 0.22)
                guard ringP > 0, ringP < 1 else { continue }
                let radius = FXMath.easeOutCubic(ringP) * (0.05 + 0.02 * Double(ring)) * w
                context.stroke(
                    Path(ellipseIn: CGRect(x: splashPoint.x - radius, y: splashPoint.y - radius * 0.26,
                                           width: radius * 2, height: radius * 0.52)),
                    with: .color(snap.world.tileFace.opacity((1 - ringP) * 0.55)),
                    lineWidth: 1.5)
            }
            var g = context
            g.blendMode = .plusLighter
            for drop in 0..<10 {
                let tr = FXTraits(index: drop, seed: seed)
                let dropP = FXMath.clamp01(after * 1.5 - tr.a * 0.2)
                guard dropP > 0, dropP < 1 else { continue }
                let angle = -Double.pi / 2 + (tr.b - 0.5) * 1.1
                let speed = (0.05 + 0.05 * tr.c) * h
                let x = splashPoint.x + cos(angle) * speed * dropP * 3
                let y = splashPoint.y + sin(angle) * speed * dropP * 3
                    + dropP * dropP * 0.14 * h
                guard y < splashPoint.y + 4 else { continue }
                FXShapes.dot(g, at: CGPoint(x: x, y: y), radius: 1.3 + 1.2 * tr.e,
                             color: snap.world.tileFace, alpha: (1 - dropP) * 0.8)
            }
        }
    }

    // MARK: Fourth of July — a three-burst volley filling the sky.

    private static func fireworkVolley(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                       _ p: Double, _ seed: UInt64) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        let shells: [(x: Double, y: Double, delay: Double, tint: Color)] = [
            (0.30, 0.30, 0.00, snap.world.accent),
            (0.55, 0.20, 0.22, snap.world.tileFace),
            (0.72, 0.32, 0.44, snap.world.accent.mix(with: snap.world.tileFace, by: 0.45)),
        ]
        var g = context
        g.blendMode = .plusLighter
        for (index, shell) in shells.enumerated() {
            let local = FXMath.clamp01((p - shell.delay) / 0.56)
            guard local > 0 else { continue }
            let center = CGPoint(x: shell.x * w, y: shell.y * h)
            if local < 0.22 {   // launch streak
                let rise = FXMath.smoothstep(local / 0.22)
                let point = CGPoint(x: center.x + sin(local * 30) * 2.5,
                                    y: FXMath.lerp(0.85 * h, center.y, rise))
                for k in 0..<5 {
                    FXShapes.dot(g, at: CGPoint(x: point.x, y: point.y + Double(k) * 6),
                                 radius: 1.6 - Double(k) * 0.2,
                                 color: shell.tint, alpha: (1 - Double(k) / 5) * 0.6)
                }
                FXShapes.glow(g, at: point, radius: 3.5, color: snap.world.tileFace, alpha: 0.85)
            } else {            // bloom, bigger than midnight's lone shell
                let bloom = (local - 0.22) / 0.78
                if bloom < 0.16 {
                    FXShapes.glow(g, at: center, radius: 30 * (1 - bloom / 0.16) + 10,
                                  color: shell.tint, alpha: (1 - bloom / 0.16) * 0.9)
                }
                for i in 0..<26 {
                    let tr = FXTraits(index: i, seed: seed &+ UInt64(index) &* 577)
                    let angle = tr.a * 2 * .pi
                    let reach = FXMath.easeOutCubic(bloom) * 0.30 * minDim * (0.75 + 0.45 * tr.b)
                    let point = CGPoint(x: center.x + cos(angle) * reach,
                                        y: center.y + sin(angle) * reach + bloom * bloom * 0.11 * h)
                    let twinkle = 0.6 + 0.4 * sin(bloom * 36 + tr.d * 6.28)
                    FXShapes.dot(g, at: point, radius: 1.5 + 1.3 * tr.c,
                                 color: shell.tint.mix(with: snap.world.tileFace, by: tr.f * 0.3),
                                 alpha: pow(1 - bloom, 1.5) * twinkle)
                }
            }
        }
    }
}
