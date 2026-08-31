import Foundation
import SwiftUI

/// The always-on layers: the world's backdrop dressing (rays, shafts, sky
/// breathing) above the scenery, the particle field itself, and small
/// foreground dressing (fireflies, press bar, bats, far fireworks).
/// Everything is a pure function of the snapshot — no state, no views,
/// one Canvas pass.
enum AmbientFieldRenderer {
    // MARK: Backdrop dressing

    static func drawBackdrop(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize) {
        for extra in snap.config.extras {
            switch extra {
            case .lightRays: drawLightRays(snap, context, size)
            case .lightShafts: drawLightShafts(snap, context, size)
            case .colorBreathing: drawColorBreathing(snap, context, size)
            case .fireflies, .pressBar, .bats, .distantFireworks, .crossingBird, .rainShowers: break
            }
        }
    }

    private static func drawLightRays(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let ray = snap.world.tileFace
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<3 {
            let fi = Double(i)
            let wobble = snap.calm ? 0.0 : 0.05 * sin(snap.rawTime * 0.11 + fi * 2.1)
            let topX = (0.22 + 0.28 * fi + 0.02 * sin(snap.rawTime * 0.07 + fi)) * w
            let tilt = (0.16 + wobble) * h
            var path = Path()
            path.move(to: CGPoint(x: topX - 12, y: -4))
            path.addLine(to: CGPoint(x: topX + 12, y: -4))
            path.addLine(to: CGPoint(x: topX + tilt + 44, y: h + 4))
            path.addLine(to: CGPoint(x: topX + tilt - 44, y: h + 4))
            path.closeSubpath()
            g.fill(path, with: .linearGradient(
                Gradient(colors: [ray.opacity(0.055), ray.opacity(0)]),
                startPoint: CGPoint(x: topX, y: 0), endPoint: CGPoint(x: topX + tilt, y: h)))
        }
    }

    private static func drawLightShafts(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let warm = snap.world.accent.mix(with: snap.world.tileFace, by: 0.6)
        var g = context
        g.blendMode = .plusLighter
        for anchor in shaftAnchors {
            let topX = anchor * w
            let drift = 0.14 * w
            var path = Path()
            path.move(to: CGPoint(x: topX - 0.05 * w, y: -4))
            path.addLine(to: CGPoint(x: topX + 0.05 * w, y: -4))
            path.addLine(to: CGPoint(x: topX + drift + 0.11 * w, y: h + 4))
            path.addLine(to: CGPoint(x: topX + drift - 0.11 * w, y: h + 4))
            path.closeSubpath()
            g.fill(path, with: .linearGradient(
                Gradient(colors: [warm.opacity(0.07), warm.opacity(0.008)]),
                startPoint: CGPoint(x: topX, y: 0), endPoint: CGPoint(x: topX + drift, y: h)))
        }
    }

    /// Library shaft geometry, shared with the dust brightener below.
    private static let shaftAnchors: [Double] = [0.28, 0.60]

    private static func shaftBoost(xUnit: Double, yUnit: Double) -> Double {
        for anchor in shaftAnchors {
            let center = anchor + 0.14 * yUnit
            let halfWidth = 0.05 + 0.06 * yUnit
            if abs(xUnit - center) < halfWidth { return 1.9 }
        }
        return 0.65
    }

    private static func drawColorBreathing(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let breathRate = snap.calm ? 0.35 : 1.0
        let breath = 0.045 + 0.035 * sin(snap.rawTime * 2 * .pi / 9.5 * breathRate)
        let center = CGPoint(x: 0.5 * w, y: 0.78 * h)
        let radius = 0.95 * max(w, h)
        var g = context
        g.blendMode = .plusLighter
        g.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                      width: radius * 2, height: radius * 2)),
               with: .radialGradient(
                Gradient(colors: [snap.world.accent.opacity(breath), snap.world.accent.opacity(0)]),
                center: center, startRadius: 0, endRadius: radius))
    }

    // MARK: The particle field

    /// `budget` is what remains of the global live-particle cap after bursts
    /// and set pieces claim their share.
    static func drawField(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize, budget: Int) {
        var desired = Double(snap.config.baseCount) * (snap.calm ? 0.5 : 1) * (1 + 0.5 * snap.energy)
        if snap.config.vocabulary == .fogWisps { desired = min(desired, 12) }
        let countF = min(desired, Double(budget))
        guard countF >= 1, size.width > 1, size.height > 1 else { return }
        switch snap.config.vocabulary {
        case .bubbles: drawBubbles(snap, context, size, countF)
        case .motes: drawMotes(snap, context, size, countF)
        case .leaves: drawLeaves(snap, context, size, countF, maple: false)
        case .mapleLeaves: drawLeaves(snap, context, size, countF, maple: true)
        case .sandStreaks: drawSandStreaks(snap, context, size, countF)
        case .dustShafts: drawDust(snap, context, size, countF)
        case .pollen: drawPollen(snap, context, size, countF)
        case .flowStreaks: drawFlowStreaks(snap, context, size, countF)
        case .inkFlecks: drawInkFlecks(snap, context, size, countF)
        case .fogWisps: drawFog(snap, context, size, countF)
        case .wheatGrains: drawWheat(snap, context, size, countF)
        case .snow: drawSnow(snap, context, size, countF)
        case .starTwinkles: drawStars(snap, context, size, countF)
        }
    }

    /// Sway shrinks as selection coherence rises — the field falls into
    /// step with the player's swipe — and calms further under Reduce Motion.
    private static func swayScale(_ snap: FXSnapshot) -> Double {
        (1 - 0.45 * snap.coherence) * (snap.calm ? 0.4 : 1)
    }

    /// Soft accent halo every third particle, scaled by selection coherence.
    private static func coherenceGlow(_ snap: FXSnapshot, _ context: GraphicsContext,
                                      index: Int, at point: CGPoint, radius: Double, alpha: Double) {
        guard snap.coherence > 0.02, index % 3 == 0 else { return }
        FXShapes.dot(context, at: point, radius: radius,
                     color: snap.world.accent, alpha: 0.10 * snap.coherence * alpha)
    }

    private static func drawBubbles(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let sway = cfg.sway * swayScale(snap)
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0xB0BB_1E50)
            let appear = FXMath.clamp01(countF - Double(i))
            let cycle = FXMath.fract(tr.b + snap.flowTime * cfg.speed * (0.6 + 0.8 * tr.c))
            let x = (tr.a + sway * sin(snap.rawTime * (0.4 + tr.f) + tr.d * 6.28)) * w
            let y = (1 - cycle) * (h + 30) - 15
            let r = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let alpha = appear * FXMath.edgeFade(cycle) * (0.26 + 0.20 * tr.f)
            guard alpha > 0.01 else { continue }
            let point = CGPoint(x: x, y: y)
            let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
            g.stroke(Path(ellipseIn: rect), with: .color(snap.world.tileFace.opacity(alpha)), lineWidth: 1)
            FXShapes.dot(g, at: CGPoint(x: x - r * 0.3, y: y - r * 0.35),
                         radius: r * 0.24, color: snap.world.tileFace, alpha: alpha * 0.8)
            coherenceGlow(snap, g, index: i, at: point, radius: r * 2.4, alpha: appear)
        }
    }

    private static func drawMotes(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let sway = cfg.sway * swayScale(snap)
        let warm = snap.world.accent.mix(with: snap.world.tileFace, by: 0.45)
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0x50_5E75)
            let appear = FXMath.clamp01(countF - Double(i))
            let cycle = FXMath.fract(tr.b + snap.flowTime * cfg.speed * (0.5 + tr.c))
            let x = (tr.a + sway * sin(snap.rawTime * (0.3 + 0.4 * tr.f) + tr.d * 6.28)) * w
            let y = (1 - cycle) * (h + 20) - 10
            let r = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let twinkle = 0.30 + 0.22 * sin(snap.rawTime * (0.5 + tr.f) + tr.d * 6.28)
            let alpha = appear * FXMath.edgeFade(cycle) * twinkle
            guard alpha > 0.01 else { continue }
            let point = CGPoint(x: x, y: y)
            FXShapes.glow(g, at: point, radius: r * 1.8,
                          color: warm.mix(with: snap.world.tileFace, by: tr.e * 0.5), alpha: alpha)
            coherenceGlow(snap, g, index: i, at: point, radius: r * 3, alpha: appear)
        }
    }

    private static func drawLeaves(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize,
                                   _ countF: Double, maple: Bool) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let sway = cfg.sway * swayScale(snap)
        let shape = maple ? FXShapes.mapleLeaf : FXShapes.leaf
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: maple ? 0x0AF7_301F : 0x1EAF_301F)
            let appear = FXMath.clamp01(countF - Double(i))
            let cycle = FXMath.fract(tr.b + snap.flowTime * cfg.speed * (0.6 + 0.8 * tr.c))
            let x = (tr.a + sway * sin(snap.rawTime * (0.45 + 0.5 * tr.f) + tr.d * 6.28)) * w
            let y = cycle * (h + 44) - 22
            let s = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let spin = (tr.c > 0.5 ? 1.0 : -1.0) * snap.rawTime * (0.4 + 0.7 * tr.c) * (snap.calm ? 0.35 : 1)
            let turn = 0.55 + 0.45 * abs(sin(snap.rawTime * (0.7 + tr.f) + tr.d * 6.28))
            let alpha = appear * FXMath.edgeFade(cycle) * 0.8
            guard alpha > 0.01 else { continue }
            let tint = snap.world.accent.mix(with: snap.world.backgroundBottom, by: tr.e * 0.5)
            FXShapes.draw(shape, in: context, at: CGPoint(x: x, y: y),
                          width: s * turn * (maple ? 1.3 : 1), height: s * (maple ? 1.3 : 1.5),
                          rotation: spin + tr.d * 6.28, color: tint, alpha: alpha)
            coherenceGlow(snap, context, index: i, at: CGPoint(x: x, y: y), radius: s * 1.4, alpha: appear)
        }
    }

    private static func drawSandStreaks(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let tint = snap.world.accent.mix(with: snap.world.tileFace, by: 0.35)
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0x5A5D_57EA)
            let appear = FXMath.clamp01(countF - Double(i))
            let speedVar = 0.6 + 0.8 * tr.c
            let cycle = FXMath.fract(tr.a + snap.flowTime * cfg.speed * speedVar)
            let x = cycle * (w + 160) - 80
            let y = (tr.b + 0.02 * swayScale(snap) * sin(snap.rawTime * (0.6 + tr.f) + tr.d * 6.28)) * h
            let length = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e) * (0.5 + speedVar * 0.6)
            let alpha = appear * FXMath.edgeFade(cycle) * (0.10 + 0.16 * tr.c)
            guard alpha > 0.01 else { continue }
            FXShapes.streak(context,
                            from: CGPoint(x: x - length, y: y + length * 0.08),
                            to: CGPoint(x: x, y: y),
                            width: 1.2, color: tint, alpha: alpha)
            coherenceGlow(snap, context, index: i, at: CGPoint(x: x, y: y), radius: 4, alpha: appear)
        }
    }

    private static func drawDust(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let tint = snap.world.tileFace.mix(with: snap.world.accent, by: 0.35)
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0xD057_D057)
            let appear = FXMath.clamp01(countF - Double(i))
            let xCycle = FXMath.fract(tr.a + snap.flowTime * cfg.speed * (0.4 + tr.c))
            let yCycle = FXMath.fract(tr.b + snap.flowTime * cfg.speed * 0.55 * (0.4 + tr.f))
            let x = xCycle * w
            let y = yCycle * h
            let wander = cfg.sway * swayScale(snap) * sin(snap.rawTime * (0.3 + 0.3 * tr.d) + tr.d * 6.28) * w
            let r = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let boost = shaftBoost(xUnit: (x + wander) / w, yUnit: y / h)
            let alpha = appear * 0.22 * boost * FXMath.edgeFade(yCycle, sharpness: 5)
            guard alpha > 0.01 else { continue }
            let point = CGPoint(x: x + wander, y: y)
            FXShapes.dot(g, at: point, radius: r, color: tint, alpha: alpha)
            coherenceGlow(snap, g, index: i, at: point, radius: r * 3, alpha: appear)
        }
    }

    private static func drawPollen(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let sway = cfg.sway * swayScale(snap)
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0x9011_E4A1)
            let appear = FXMath.clamp01(countF - Double(i))
            let petalKind = i % 3 == 0
            let rate = cfg.speed * (petalKind ? 1.4 : 0.8) * (0.6 + 0.8 * tr.c)
            let cycle = FXMath.fract(tr.b + snap.flowTime * rate)
            let x = (tr.a + sway * sin(snap.rawTime * (0.4 + 0.5 * tr.f) + tr.d * 6.28)) * w
            let y = (petalKind ? cycle : 1 - cycle) * (h + 30) - 15
            let alpha = appear * FXMath.edgeFade(cycle) * (petalKind ? 0.7 : 0.4)
            guard alpha > 0.01 else { continue }
            let point = CGPoint(x: x, y: y)
            if petalKind {
                let s = FXMath.lerp(3.4, cfg.sizeRange.upperBound, tr.e)
                FXShapes.draw(FXShapes.petal, in: context, at: point,
                              width: s, height: s * 1.6,
                              rotation: snap.rawTime * (snap.calm ? 0.2 : 0.6) * (tr.c > 0.5 ? 1 : -1) + tr.d * 6.28,
                              color: snap.world.tileFace.mix(with: snap.world.accent, by: 0.25 + tr.e * 0.3),
                              alpha: alpha)
            } else {
                FXShapes.glow(g, at: point, radius: FXMath.lerp(cfg.sizeRange.lowerBound, 2.6, tr.e) * 1.6,
                              color: snap.world.accent, alpha: alpha)
            }
            coherenceGlow(snap, g, index: i, at: point, radius: 6, alpha: appear)
        }
    }

    private static func drawFlowStreaks(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0x41_5E4A)
            let appear = FXMath.clamp01(countF - Double(i))
            let layer = 0.45 + 0.9 * tr.c   // parallax: nearer streaks run faster
            let cycle = FXMath.fract(tr.a + snap.flowTime * cfg.speed * layer)
            let x = cycle * (w + 200) - 100
            let baseY = (0.06 + 0.88 * tr.b) * h
            let y = baseY + sin(x / w * 4 * .pi * (0.5 + 0.5 * tr.f) + tr.d * 6.28) * 7
            let length = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e) * layer
            let alpha = appear * FXMath.edgeFade(cycle) * (0.10 + 0.18 * tr.c)
            guard alpha > 0.01 else { continue }
            let tint = snap.world.accent.mix(with: snap.world.tileFace, by: 0.3 + 0.4 * tr.f)
            FXShapes.streak(context,
                            from: CGPoint(x: x - length, y: y + 1.5),
                            to: CGPoint(x: x, y: y),
                            width: 1 + tr.c, color: tint, alpha: alpha)
            coherenceGlow(snap, context, index: i, at: CGPoint(x: x, y: y), radius: 4, alpha: appear)
        }
    }

    private static func drawInkFlecks(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let sway = cfg.sway * swayScale(snap)
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0x14C_F1EC)
            let appear = FXMath.clamp01(countF - Double(i))
            let cycle = FXMath.fract(tr.b + snap.flowTime * cfg.speed * (0.5 + tr.c))
            let x = (tr.a + sway * sin(snap.rawTime * (0.5 + tr.f) + tr.d * 6.28)) * w
            let y = cycle * (h + 16) - 8
            let r = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let inkRed = tr.e > 0.86
            let alpha = appear * FXMath.edgeFade(cycle) * (inkRed ? 0.55 : 0.30)
            guard alpha > 0.01 else { continue }
            let point = CGPoint(x: x, y: y)
            FXShapes.dot(context, at: point, radius: r,
                         color: inkRed ? snap.world.accent : snap.world.tileFace, alpha: alpha)
            coherenceGlow(snap, context, index: i, at: point, radius: r * 3.5, alpha: appear)
        }
    }

    private static func drawFog(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let fog = snap.world.tileFace.mix(with: snap.world.backgroundBottom, by: 0.55)
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0xF06_F06)
            let appear = FXMath.clamp01(countF - Double(i))
            let cycle = FXMath.fract(tr.a + snap.flowTime * cfg.speed * (0.5 + tr.c))
            let x = cycle * (w + 360) - 180
            let y = (0.08 + 0.8 * tr.b) * h + sin(snap.rawTime * 0.05 + tr.d * 6.28) * 12
            let r = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let alpha = appear * FXMath.edgeFade(cycle, sharpness: 4) * (0.05 + 0.045 * tr.f)
            guard alpha > 0.008 else { continue }
            let center = CGPoint(x: x, y: y)
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.55, width: r * 2, height: r * 1.1)),
                         with: .radialGradient(
                            Gradient(colors: [fog.opacity(alpha), fog.opacity(0)]),
                            center: center, startRadius: 0, endRadius: r))
        }
    }

    private static func drawWheat(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let sway = cfg.sway * swayScale(snap)
        let gold = snap.world.accent.mix(with: snap.world.tileFace, by: 0.3)
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0x37EA_7000)
            let appear = FXMath.clamp01(countF - Double(i))
            let cycle = FXMath.fract(tr.b + snap.flowTime * cfg.speed * (0.6 + 0.8 * tr.c))
            let tilt = sin(snap.rawTime * (0.5 + 0.4 * tr.f) + tr.d * 6.28)
            let x = (tr.a + sway * tilt) * w
            let y = cycle * (h + 24) - 12
            let s = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let alpha = appear * FXMath.edgeFade(cycle) * 0.55
            guard alpha > 0.01 else { continue }
            FXShapes.draw(FXShapes.grain, in: context, at: CGPoint(x: x, y: y),
                          width: s, height: s * 2.2,
                          rotation: 0.5 + tilt * 0.35 * swayScale(snap),
                          color: gold, alpha: alpha)
            coherenceGlow(snap, context, index: i, at: CGPoint(x: x, y: y), radius: s * 2, alpha: appear)
        }
    }

    private static func drawSnow(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        let sway = cfg.sway * swayScale(snap)
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0x5401_4F1A)
            let appear = FXMath.clamp01(countF - Double(i))
            let depth = 0.35 + 0.65 * tr.e   // bigger flakes fall nearer and faster
            let cycle = FXMath.fract(tr.b + snap.flowTime * cfg.speed * depth * (0.7 + 0.5 * tr.c))
            let x = (tr.a + sway * depth * sin(snap.rawTime * (0.35 + 0.4 * tr.f) + tr.d * 6.28)) * w
            let y = cycle * (h + 24) - 12
            let r = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let alpha = appear * FXMath.edgeFade(cycle) * (0.30 + 0.45 * depth)
            guard alpha > 0.01 else { continue }
            let point = CGPoint(x: x, y: y)
            FXShapes.dot(context, at: point, radius: r, color: snap.world.tileFace, alpha: alpha)
            coherenceGlow(snap, context, index: i, at: point, radius: r * 2.6, alpha: appear)
        }
    }

    private static func drawStars(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize, _ countF: Double) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cfg = snap.config
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<Int(countF.rounded(.up)) {
            let tr = FXTraits(index: i, seed: 0x57A2_57A2)
            let appear = FXMath.clamp01(countF - Double(i))
            let point = CGPoint(x: tr.a * w, y: tr.b * 0.9 * h)
            let rate = snap.calm ? 0.4 : 1.0
            let twinkle = sin(snap.rawTime * (0.4 + 1.2 * tr.c) * rate + tr.d * 6.28)
            let bright = 0.16 + 0.72 * pow(max(0, twinkle), 3)
            let r = FXMath.lerp(cfg.sizeRange.lowerBound, cfg.sizeRange.upperBound, tr.e)
            let alpha = appear * bright * (1 + 0.2 * snap.coherence)
            guard alpha > 0.01 else { continue }
            let tint = snap.world.tileFace.mix(with: snap.world.accent, by: tr.f * 0.5)
            FXShapes.dot(g, at: point, radius: r, color: tint, alpha: min(1, alpha))
            if tr.e > 0.88, bright > 0.6 {
                FXShapes.draw(FXShapes.sparkle, in: g, at: point, width: r * 8, height: r * 8,
                              rotation: 0, color: tint, alpha: alpha * 0.45)
            }
        }
    }

    // MARK: Foreground dressing

    static func drawDressing(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize) {
        for extra in snap.config.extras {
            switch extra {
            case .fireflies: drawFireflies(snap, context, size)
            case .pressBar: if !snap.calm { drawPressBar(snap, context, size) }
            case .bats: if !snap.calm { drawAmbientBats(snap, context, size) }
            case .distantFireworks: if !snap.calm { drawDistantFireworks(snap, context, size) }
            case .crossingBird: if !snap.calm { drawCrossingBird(snap, context, size) }
            case .rainShowers: if !snap.calm { drawRainShowers(snap, context, size) }
            case .lightRays, .lightShafts, .colorBreathing: break
            }
        }
    }

    private static func drawFireflies(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cycleLength = snap.calm ? 11.0 : 7.0
        var g = context
        g.blendMode = .plusLighter
        for i in 0..<4 {
            let k = (snap.rawTime + Double(i) * 1.9) / cycleLength
            let slot = UInt64(k.rounded(.down))
            let tr = FXTraits(index: i, seed: 0xF12E_F17 &+ slot &* 0x9E37)
            let phase = FXMath.fract(k)
            let life = FXMath.bell(phase)
            let glowAmount = life * life * (0.5 + 0.5 * snap.energy) * 0.8
            guard glowAmount > 0.02 else { continue }
            let wanderScale = snap.calm ? 2.0 : 6.0
            let x = (0.1 + 0.8 * tr.a) * w + sin(snap.rawTime * 0.8 + tr.d * 6.28) * wanderScale
            let y = (0.2 + 0.55 * tr.b) * h + sin(snap.rawTime * 0.6 + tr.c * 6.28) * wanderScale
            FXShapes.glow(g, at: CGPoint(x: x, y: y), radius: 7,
                          color: snap.world.accent, alpha: glowAmount)
            FXShapes.dot(g, at: CGPoint(x: x, y: y), radius: 1.4,
                         color: snap.world.tileFace, alpha: glowAmount)
        }
    }

    private static func drawPressBar(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let period = 3.6 - 0.6 * snap.energy   // the press quickens with streaks
        let phase = FXMath.fract(snap.rawTime / period)
        var travel = 0.0
        var contact = 0.0
        if phase < 0.45 {
            travel = FXMath.smoothstep(phase / 0.45)
        } else if phase < 0.55 {
            travel = 1
            contact = FXMath.bell((phase - 0.45) / 0.10)
        } else if phase < 0.78 {
            travel = 1 - FXMath.smoothstep((phase - 0.55) / 0.23)
        }
        guard travel > 0.001 else { return }
        let y = (0.10 + 0.76 * travel) * h
        let inset = 0.16 * w
        var g = context
        g.blendMode = .plusLighter
        FXShapes.streak(g, from: CGPoint(x: inset, y: y), to: CGPoint(x: w - inset, y: y),
                        width: 2, color: snap.world.accent, alpha: 0.10 + 0.10 * contact)
        FXShapes.streak(g, from: CGPoint(x: inset + 12, y: y + 3), to: CGPoint(x: w - inset - 12, y: y + 3),
                        width: 1, color: snap.world.tileFace, alpha: 0.05 + 0.05 * contact)
    }

    private static func drawAmbientBats(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cycleLength = 11.0
        let k = snap.rawTime / cycleLength
        let slot = UInt64(k.rounded(.down))
        let phase = FXMath.fract(k)
        guard phase < 0.26 else { return }
        let progress = phase / 0.26
        for i in 0..<3 {
            let tr = FXTraits(index: i, seed: 0xBA7_F1B &+ slot &* 0x9E37)
            let x = FXMath.lerp(-0.12, 1.12, FXMath.clamp01(progress + (tr.a - 0.5) * 0.12)) * w
            let y = (0.14 + 0.22 * tr.b) * h + sin(progress * 6 * .pi + tr.d * 6.28) * 14
            let flap = sin(snap.rawTime * 11 + tr.d * 6.28)
            let s = 12 + 8 * tr.e
            FXShapes.draw(FXShapes.bat(flap: flap), in: context, at: CGPoint(x: x, y: y),
                          width: s * 1.7, height: s, rotation: 0,
                          color: snap.world.backgroundTop,
                          alpha: FXMath.bell(progress) * 0.9)
        }
    }

    /// Winter: a lone accent-tinted bird crosses the upper sky every so
    /// often — one small silhouette, wings beating.
    private static func drawCrossingBird(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cycleLength = 13.0
        let k = snap.rawTime / cycleLength
        let slot = UInt64(k.rounded(.down))
        let phase = FXMath.fract(k)
        guard phase < 0.27 else { return }
        let progress = phase / 0.27
        let tr = FXTraits(index: 0, seed: 0xCA2D_1A1 &+ slot &* 0x9E37)
        let direction: Double = tr.c > 0.5 ? 1 : -1
        let x = (direction > 0 ? progress * 1.24 - 0.12 : 1.12 - progress * 1.24) * w
        let y = (0.15 + 0.12 * tr.b) * h + sin(progress * 5 * .pi + tr.d * 6.28) * 9
        let flap = sin(snap.rawTime * 9 + tr.d * 6.28)
        let alpha = FXMath.bell(progress) * 0.85
        let bird = snap.world.accent
        let point = CGPoint(x: x, y: y)
        var body = Path()
        body.addEllipse(in: CGRect(x: x - 5.5, y: y - 2.2, width: 11, height: 4.4))
        body.addEllipse(in: CGRect(x: x + direction * 4.4 - 2.4, y: y - 3.4, width: 4.8, height: 3.8))
        body.move(to: CGPoint(x: x + direction * 5.4, y: y - 3.2))          // crest
        body.addLine(to: CGPoint(x: x + direction * 7.2, y: y - 6.2))
        body.addLine(to: CGPoint(x: x + direction * 7.8, y: y - 2.6))
        body.closeSubpath()
        body.move(to: CGPoint(x: x - direction * 4.4, y: y - 1.2))          // tail wedge
        body.addLine(to: CGPoint(x: x - direction * 9.5, y: y - 2.8))
        body.addLine(to: CGPoint(x: x - direction * 9.5, y: y + 2.2))
        body.addLine(to: CGPoint(x: x - direction * 4.4, y: y + 1.4))
        body.closeSubpath()
        context.fill(body, with: .color(bird.opacity(alpha)))
        FXShapes.draw(FXShapes.petal, in: context, at: CGPoint(x: point.x, y: point.y - 3),
                      width: 6, height: 13 * (0.3 + 0.7 * abs(flap)),
                      rotation: -flap * 0.5 * direction, color: bird, alpha: alpha * 0.9)
    }

    /// Spring: a passing shower — angled rain streaks that fade in for a
    /// stretch, then move on.
    private static func drawRainShowers(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let cycleLength = 26.0
        let phase = FXMath.fract(snap.rawTime / cycleLength)
        guard phase < 0.35 else { return }
        let shower = FXMath.bell(phase / 0.35)
        guard shower > 0.03 else { return }
        let tint = snap.world.tileFace.mix(with: snap.world.accent, by: 0.2)
        for i in 0..<24 {
            let tr = FXTraits(index: i, seed: 0x2A14_D209)
            let fall = FXMath.fract(tr.b + snap.rawTime * (0.85 + 0.4 * tr.c))
            let x = (tr.a + fall * 0.05) * w
            let y = fall * (h + 40) - 20
            let length = 10 + 7 * tr.e
            FXShapes.streak(context,
                            from: CGPoint(x: x, y: y),
                            to: CGPoint(x: x - length * 0.22, y: y - length),
                            width: 1,
                            color: tint,
                            alpha: shower * (0.14 + 0.12 * tr.f) * FXMath.edgeFade(fall))
        }
    }

    private static func drawDistantFireworks(_ snap: FXSnapshot, _ context: GraphicsContext, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        var g = context
        g.blendMode = .plusLighter
        for lane in 0..<2 {
            let cycleLength = 8.5
            let k = (snap.rawTime + Double(lane) * 4.1) / cycleLength
            let slot = UInt64(k.rounded(.down)) &+ UInt64(lane) &* 977
            let phase = FXMath.fract(k)
            guard phase < 0.22 else { continue }
            let progress = phase / 0.22
            let tr = FXTraits(index: lane, seed: 0xF12E_770 &+ slot &* 0x9E37)
            let center = CGPoint(x: (0.15 + 0.7 * tr.a) * w, y: (0.10 + 0.30 * tr.b) * h)
            let reach = (0.030 + 0.025 * tr.e) * minDim
            for sparkIndex in 0..<10 {
                let str = FXTraits(index: sparkIndex, seed: slot &+ 0xBEEF)
                let angle = str.a * 2 * .pi
                let distance = FXMath.easeOutCubic(progress) * reach * (0.7 + 0.5 * str.c)
                let point = CGPoint(x: center.x + cos(angle) * distance,
                                    y: center.y + sin(angle) * distance + progress * progress * 6)
                let alpha = pow(1 - progress, 2) * 0.5
                FXShapes.dot(g, at: point, radius: 0.9,
                             color: snap.world.accent.mix(with: snap.world.tileFace, by: str.f * 0.5),
                             alpha: alpha)
            }
        }
    }
}
