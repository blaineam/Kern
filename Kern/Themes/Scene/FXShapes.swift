import Foundation
import SwiftUI

/// Shared silhouettes and micro-draw helpers. Every silhouette is a simple
/// filled `Path` built in a unit box centered on the origin (−0.5…0.5), so
/// renderers place them with translate–rotate–scale and one fill — stylized
/// geometry, not illustration.
enum FXShapes {
    // MARK: Draw helpers

    static func draw(_ path: Path, in context: GraphicsContext, at point: CGPoint,
                     width: Double, height: Double, rotation: Double,
                     color: Color, alpha: Double) {
        guard alpha > 0.004 else { return }
        var c = context
        c.translateBy(x: point.x, y: point.y)
        if rotation != 0 { c.rotate(by: .radians(rotation)) }
        c.scaleBy(x: width, y: height)
        c.fill(path, with: .color(color.opacity(alpha)))
    }

    static func dot(_ context: GraphicsContext, at point: CGPoint,
                    radius: Double, color: Color, alpha: Double) {
        guard alpha > 0.004, radius > 0.05 else { return }
        let rect = CGRect(x: point.x - radius, y: point.y - radius,
                          width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
    }

    /// Cheap two-circle glow — no gradient allocation in the hot loop.
    static func glow(_ context: GraphicsContext, at point: CGPoint,
                     radius: Double, color: Color, alpha: Double) {
        dot(context, at: point, radius: radius, color: color, alpha: alpha * 0.35)
        dot(context, at: point, radius: radius * 0.42, color: color, alpha: alpha)
    }

    static func streak(_ context: GraphicsContext, from: CGPoint, to: CGPoint,
                       width: Double, color: Color, alpha: Double) {
        guard alpha > 0.004 else { return }
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        context.stroke(path, with: .color(color.opacity(alpha)),
                       style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// Adds a thin filled quad between two points — antlers, spokes, limbs.
    static func thinLimb(into path: inout Path, from: CGPoint, to: CGPoint, width: Double) {
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = max(sqrt(dx * dx + dy * dy), 0.0001)
        let nx = -dy / length * width / 2
        let ny = dx / length * width / 2
        path.move(to: CGPoint(x: from.x + nx, y: from.y + ny))
        path.addLine(to: CGPoint(x: to.x + nx, y: to.y + ny))
        path.addLine(to: CGPoint(x: to.x - nx, y: to.y - ny))
        path.addLine(to: CGPoint(x: from.x - nx, y: from.y - ny))
        path.closeSubpath()
    }

    // MARK: Ambient vocabulary shapes

    private static func centered(_ path: Path) -> Path {
        path.applying(CGAffineTransform(translationX: -0.5, y: -0.5))
    }

    /// Simple pointed leaf, tip up.
    static let leaf: Path = centered(Path { p in
        p.move(to: CGPoint(x: 0.5, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0.5, y: 1), control: CGPoint(x: 0.98, y: 0.5))
        p.addQuadCurve(to: CGPoint(x: 0.5, y: 0), control: CGPoint(x: 0.02, y: 0.5))
        p.closeSubpath()
    })

    /// Three-lobed maple leaf with a stem, tip up.
    static let mapleLeaf: Path = centered(Path { p in
        p.move(to: CGPoint(x: 0.5, y: 1.0))
        p.addLine(to: CGPoint(x: 0.5, y: 0.78))
        p.addQuadCurve(to: CGPoint(x: 0.06, y: 0.52), control: CGPoint(x: 0.24, y: 0.76))
        p.addQuadCurve(to: CGPoint(x: 0.30, y: 0.36), control: CGPoint(x: 0.22, y: 0.44))
        p.addQuadCurve(to: CGPoint(x: 0.50, y: 0.02), control: CGPoint(x: 0.34, y: 0.12))
        p.addQuadCurve(to: CGPoint(x: 0.70, y: 0.36), control: CGPoint(x: 0.66, y: 0.12))
        p.addQuadCurve(to: CGPoint(x: 0.94, y: 0.52), control: CGPoint(x: 0.78, y: 0.44))
        p.addQuadCurve(to: CGPoint(x: 0.50, y: 0.78), control: CGPoint(x: 0.76, y: 0.76))
        p.closeSubpath()
    })

    static let petal: Path = centered(Path(ellipseIn: CGRect(x: 0.26, y: 0, width: 0.48, height: 1)))

    static let grain: Path = centered(Path(ellipseIn: CGRect(x: 0.34, y: 0, width: 0.32, height: 1)))

    /// A drifting page, gently bowed. Wider than tall when drawn.
    static let page: Path = centered(Path { p in
        p.move(to: CGPoint(x: 0, y: 0.10))
        p.addQuadCurve(to: CGPoint(x: 1, y: 0), control: CGPoint(x: 0.5, y: -0.14))
        p.addLine(to: CGPoint(x: 1, y: 0.90))
        p.addQuadCurve(to: CGPoint(x: 0, y: 1), control: CGPoint(x: 0.5, y: 1.14))
        p.closeSubpath()
    })

    /// Four-point sparkle in the unit box.
    static let sparkle: Path = centered(Path { p in
        p.move(to: CGPoint(x: 0.5, y: 0))
        p.addLine(to: CGPoint(x: 0.59, y: 0.5))
        p.addLine(to: CGPoint(x: 0.5, y: 1))
        p.addLine(to: CGPoint(x: 0.41, y: 0.5))
        p.closeSubpath()
        p.move(to: CGPoint(x: 0, y: 0.5))
        p.addLine(to: CGPoint(x: 0.5, y: 0.59))
        p.addLine(to: CGPoint(x: 1, y: 0.5))
        p.addLine(to: CGPoint(x: 0.5, y: 0.41))
        p.closeSubpath()
    })

    // MARK: Signature silhouettes

    /// Whale back breaking the surface: hump plus dorsal fin.
    static let whaleBack: Path = centered(Path { p in
        p.move(to: CGPoint(x: 0, y: 1))
        p.addCurve(to: CGPoint(x: 0.5, y: 0.10),
                   control1: CGPoint(x: 0.14, y: 0.62), control2: CGPoint(x: 0.30, y: 0.10))
        p.addCurve(to: CGPoint(x: 1, y: 1),
                   control1: CGPoint(x: 0.70, y: 0.10), control2: CGPoint(x: 0.86, y: 0.62))
        p.closeSubpath()
        p.move(to: CGPoint(x: 0.47, y: 0.16))
        p.addQuadCurve(to: CGPoint(x: 0.56, y: -0.08), control: CGPoint(x: 0.49, y: -0.02))
        p.addQuadCurve(to: CGPoint(x: 0.62, y: 0.16), control: CGPoint(x: 0.60, y: 0.02))
        p.closeSubpath()
    })

    /// Leaping fish, nose pointing +x.
    static let fish: Path = centered(Path { p in
        p.move(to: CGPoint(x: 0.02, y: 0.50))
        p.addQuadCurve(to: CGPoint(x: 0.66, y: 0.38), control: CGPoint(x: 0.30, y: 0.12))
        p.addLine(to: CGPoint(x: 0.98, y: 0.14))
        p.addLine(to: CGPoint(x: 0.84, y: 0.50))
        p.addLine(to: CGPoint(x: 0.98, y: 0.86))
        p.addLine(to: CGPoint(x: 0.66, y: 0.62))
        p.addQuadCurve(to: CGPoint(x: 0.02, y: 0.50), control: CGPoint(x: 0.30, y: 0.88))
        p.closeSubpath()
    })

    /// Cornucopia horn, mouth open to the right, tip curling low-left.
    static let horn: Path = centered(Path { p in
        p.move(to: CGPoint(x: 0.98, y: 0.28))
        p.addQuadCurve(to: CGPoint(x: 0.10, y: 0.50), control: CGPoint(x: 0.40, y: 0.08))
        p.addQuadCurve(to: CGPoint(x: 0.18, y: 0.64), control: CGPoint(x: 0.02, y: 0.64))
        p.addQuadCurve(to: CGPoint(x: 0.60, y: 0.66), control: CGPoint(x: 0.32, y: 0.74))
        p.addQuadCurve(to: CGPoint(x: 0.98, y: 0.72), control: CGPoint(x: 0.82, y: 0.74))
        p.closeSubpath()
    })

    /// Hopping bunny, facing +x: round haunch and body, long ears (one
    /// upright, one laid back), a nub of tail.
    static let bunny: Path = centered(Path { p in
        p.addEllipse(in: CGRect(x: 0.08, y: 0.34, width: 0.36, height: 0.46))   // haunch
        p.addEllipse(in: CGRect(x: 0.26, y: 0.42, width: 0.46, height: 0.38))   // body
        p.addEllipse(in: CGRect(x: 0.60, y: 0.28, width: 0.27, height: 0.25))   // head
        p.move(to: CGPoint(x: 0.66, y: 0.34))                                    // upright ear
        p.addQuadCurve(to: CGPoint(x: 0.70, y: 0.02), control: CGPoint(x: 0.62, y: 0.16))
        p.addQuadCurve(to: CGPoint(x: 0.76, y: 0.34), control: CGPoint(x: 0.78, y: 0.16))
        p.closeSubpath()
        p.move(to: CGPoint(x: 0.73, y: 0.36))                                    // laid-back ear
        p.addQuadCurve(to: CGPoint(x: 0.92, y: 0.10), control: CGPoint(x: 0.76, y: 0.18))
        p.addQuadCurve(to: CGPoint(x: 0.82, y: 0.38), control: CGPoint(x: 0.90, y: 0.24))
        p.closeSubpath()
        p.addEllipse(in: CGRect(x: 0.56, y: 0.72, width: 0.19, height: 0.11))   // front paws
        p.addEllipse(in: CGRect(x: 0.04, y: 0.42, width: 0.14, height: 0.14))   // tail
    })

    /// Bat silhouette; `flap` in −1…1 lifts and drops the wingtips.
    static func bat(flap: Double) -> Path {
        let tipY = 0.30 + 0.26 * flap
        return centered(Path { p in
            p.addEllipse(in: CGRect(x: 0.44, y: 0.38, width: 0.12, height: 0.28))
            p.move(to: CGPoint(x: 0.46, y: 0.40))
            p.addLine(to: CGPoint(x: 0.475, y: 0.30))
            p.addLine(to: CGPoint(x: 0.50, y: 0.40))
            p.addLine(to: CGPoint(x: 0.525, y: 0.30))
            p.addLine(to: CGPoint(x: 0.54, y: 0.40))
            p.closeSubpath()
            p.move(to: CGPoint(x: 0.46, y: 0.46))
            p.addQuadCurve(to: CGPoint(x: 0.04, y: tipY), control: CGPoint(x: 0.26, y: tipY - 0.14))
            p.addQuadCurve(to: CGPoint(x: 0.24, y: 0.56), control: CGPoint(x: 0.10, y: 0.56))
            p.addQuadCurve(to: CGPoint(x: 0.40, y: 0.60), control: CGPoint(x: 0.30, y: 0.64))
            p.addQuadCurve(to: CGPoint(x: 0.46, y: 0.58), control: CGPoint(x: 0.44, y: 0.62))
            p.closeSubpath()
            p.move(to: CGPoint(x: 0.54, y: 0.46))
            p.addQuadCurve(to: CGPoint(x: 0.96, y: tipY), control: CGPoint(x: 0.74, y: tipY - 0.14))
            p.addQuadCurve(to: CGPoint(x: 0.76, y: 0.56), control: CGPoint(x: 0.90, y: 0.56))
            p.addQuadCurve(to: CGPoint(x: 0.60, y: 0.60), control: CGPoint(x: 0.70, y: 0.64))
            p.addQuadCurve(to: CGPoint(x: 0.54, y: 0.58), control: CGPoint(x: 0.56, y: 0.62))
            p.closeSubpath()
        })
    }

    /// Walking stag, facing right; `legSwing` (radians-ish, small) drives
    /// the diagonal stride pairs.
    static func stag(legSwing: Double) -> Path {
        let stride = sin(legSwing) * 0.085
        return centered(Path { p in
            p.addEllipse(in: CGRect(x: 0.18, y: 0.36, width: 0.44, height: 0.20))
            // Neck wedge and head.
            p.move(to: CGPoint(x: 0.54, y: 0.46))
            p.addQuadCurve(to: CGPoint(x: 0.68, y: 0.19), control: CGPoint(x: 0.58, y: 0.30))
            p.addLine(to: CGPoint(x: 0.75, y: 0.19))
            p.addQuadCurve(to: CGPoint(x: 0.64, y: 0.50), control: CGPoint(x: 0.72, y: 0.34))
            p.closeSubpath()
            p.addEllipse(in: CGRect(x: 0.66, y: 0.145, width: 0.155, height: 0.085))
            // Ear and tail nubs.
            p.move(to: CGPoint(x: 0.67, y: 0.16))
            p.addLine(to: CGPoint(x: 0.62, y: 0.09))
            p.addLine(to: CGPoint(x: 0.70, y: 0.13))
            p.closeSubpath()
            p.move(to: CGPoint(x: 0.20, y: 0.40))
            p.addLine(to: CGPoint(x: 0.15, y: 0.34))
            p.addLine(to: CGPoint(x: 0.23, y: 0.36))
            p.closeSubpath()
            // Antlers: thin filled beams with one tine each.
            thinLimb(into: &p, from: CGPoint(x: 0.70, y: 0.17), to: CGPoint(x: 0.62, y: 0.01), width: 0.022)
            thinLimb(into: &p, from: CGPoint(x: 0.66, y: 0.09), to: CGPoint(x: 0.575, y: 0.055), width: 0.018)
            thinLimb(into: &p, from: CGPoint(x: 0.73, y: 0.17), to: CGPoint(x: 0.80, y: 0.01), width: 0.022)
            thinLimb(into: &p, from: CGPoint(x: 0.77, y: 0.09), to: CGPoint(x: 0.855, y: 0.055), width: 0.018)
            // Legs: diagonal pairs swing in opposition.
            thinLimb(into: &p, from: CGPoint(x: 0.55, y: 0.50), to: CGPoint(x: 0.56 + stride, y: 0.88), width: 0.045)
            thinLimb(into: &p, from: CGPoint(x: 0.48, y: 0.52), to: CGPoint(x: 0.47 - stride, y: 0.88), width: 0.045)
            thinLimb(into: &p, from: CGPoint(x: 0.30, y: 0.52), to: CGPoint(x: 0.31 - stride, y: 0.88), width: 0.05)
            thinLimb(into: &p, from: CGPoint(x: 0.24, y: 0.50), to: CGPoint(x: 0.22 + stride, y: 0.88), width: 0.05)
        })
    }

    // MARK: Vocabulary particle

    /// Draws one particle in the world's ambient shape language — bursts
    /// call this so celebrations stay in-vocabulary.
    static func vocabularyParticle(_ context: GraphicsContext, kind: WorldFXConfig.Vocabulary,
                                   world: World, at point: CGPoint, size: Double,
                                   rotation: Double, alpha: Double, mix: Double) {
        switch kind {
        case .bubbles:
            let rect = CGRect(x: point.x - size, y: point.y - size, width: size * 2, height: size * 2)
            context.stroke(Path(ellipseIn: rect),
                           with: .color(world.tileFace.opacity(alpha)), lineWidth: 1)
        case .motes, .dustShafts, .inkFlecks:
            dot(context, at: point, radius: size * 0.6,
                color: world.tileFace.mix(with: world.accent, by: mix * 0.6), alpha: alpha)
        case .leaves:
            draw(leaf, in: context, at: point, width: size, height: size * 1.5, rotation: rotation,
                 color: world.accent.mix(with: world.backgroundBottom, by: mix * 0.5), alpha: alpha)
        case .mapleLeaves:
            draw(mapleLeaf, in: context, at: point, width: size * 1.4, height: size * 1.4, rotation: rotation,
                 color: world.accent.mix(with: world.backgroundBottom, by: mix * 0.45), alpha: alpha)
        case .sandStreaks, .flowStreaks:
            let half = size * 0.9
            let from = CGPoint(x: point.x - cos(rotation) * half, y: point.y - sin(rotation) * half)
            let to = CGPoint(x: point.x + cos(rotation) * half, y: point.y + sin(rotation) * half)
            streak(context, from: from, to: to, width: 1.4,
                   color: world.accent.mix(with: world.tileFace, by: 0.4), alpha: alpha)
        case .pollen:
            draw(petal, in: context, at: point, width: size, height: size * 1.6, rotation: rotation,
                 color: world.tileFace.mix(with: world.accent, by: 0.3 + mix * 0.4), alpha: alpha)
        case .fogWisps:
            dot(context, at: point, radius: size * 2.2,
                color: world.tileFace.mix(with: world.backgroundBottom, by: 0.5), alpha: alpha * 0.4)
        case .wheatGrains:
            draw(grain, in: context, at: point, width: size, height: size * 2.2, rotation: rotation,
                 color: world.accent.mix(with: world.tileFace, by: 0.3), alpha: alpha)
        case .snow:
            dot(context, at: point, radius: size * 0.7, color: world.tileFace, alpha: alpha)
        case .starTwinkles:
            draw(sparkle, in: context, at: point, width: size * 3, height: size * 3, rotation: rotation,
                 color: world.accent.mix(with: world.tileFace, by: mix * 0.5), alpha: alpha)
        }
    }
}
