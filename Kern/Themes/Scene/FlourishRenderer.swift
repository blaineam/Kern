import Foundation
import SwiftUI

/// Event-driven flourishes: the word-found ripple, accent and vocabulary
/// bursts, and the puzzle-complete glow. All are drawn as functions of
/// elapsed time from small value records — nothing here animates SwiftUI
/// views or holds per-frame state.
enum FlourishRenderer {
    /// Live burst particles right now — the field renderer subtracts this
    /// from the global particle budget.
    static func burstLoad(_ bursts: [FXBurst], at date: Date) -> Int {
        bursts.reduce(0) { $0 + $1.activeParticleCount(at: date) }
    }

    // MARK: Pulses

    static func drawPulses(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        let center = CGPoint(x: w / 2, y: h / 2)
        for pulse in snap.pulses {
            let duration = pulse.gentle ? FXPulse.gentleDuration : FXPulse.duration
            let elapsed = snap.now.timeIntervalSince(pulse.start)
            guard elapsed >= 0, elapsed < duration else { continue }
            let progress = elapsed / duration
            if pulse.gentle {
                // Becalmed: a soft, stationary glow that breathes once.
                let alpha = FXMath.bell(progress) * 0.20 * pulse.strength
                let radius = minDim * 0.30
                var g = context
                g.blendMode = .plusLighter
                g.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                              width: radius * 2, height: radius * 2)),
                       with: .radialGradient(
                        Gradient(colors: [snap.world.accent.opacity(alpha), snap.world.accent.opacity(0)]),
                        center: center, startRadius: 0, endRadius: radius))
            } else {
                let radius = FXMath.easeOutCubic(progress) * minDim * (0.28 + 0.34 * pulse.strength)
                let fade = pow(1 - progress, 1.6)
                let ring = CGRect(x: center.x - radius, y: center.y - radius,
                                  width: radius * 2, height: radius * 2)
                var g = context
                g.blendMode = .plusLighter
                g.stroke(Path(ellipseIn: ring),
                         with: .color(snap.world.accent.opacity(fade * 0.55)),
                         lineWidth: 2 + 9 * (1 - progress))
                g.stroke(Path(ellipseIn: ring.insetBy(dx: -6, dy: -6)),
                         with: .color(snap.world.tileFace.opacity(fade * 0.16)),
                         lineWidth: 1.5)
                let glowRadius = max(radius * 0.7, 1)
                g.fill(Path(ellipseIn: CGRect(x: center.x - glowRadius, y: center.y - glowRadius,
                                              width: glowRadius * 2, height: glowRadius * 2)),
                       with: .radialGradient(
                        Gradient(colors: [snap.world.accent.opacity(fade * 0.14), snap.world.accent.opacity(0)]),
                        center: center, startRadius: 0, endRadius: glowRadius))
            }
        }
    }

    // MARK: Bursts

    static func drawBursts(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let minDim = min(w, h)
        for burst in snap.bursts {
            let elapsed = snap.now.timeIntervalSince(burst.start)
            guard elapsed >= 0, elapsed < FXBurst.duration else { continue }
            let progress = elapsed / FXBurst.duration
            let center = CGPoint(x: burst.center.x * w, y: burst.center.y * h)
            let fade = pow(1 - progress, 1.4)
            var g = context
            if !burst.vocabulary { g.blendMode = .plusLighter }
            for i in 0..<burst.count {
                let tr = FXTraits(index: i, seed: burst.seed)
                let angle = tr.a * 2 * .pi
                let reach = FXMath.easeOutCubic(progress) * burst.scale * minDim * (0.55 + 0.6 * tr.b)
                let point = CGPoint(
                    x: center.x + cos(angle) * reach,
                    y: center.y + sin(angle) * reach + progress * progress * 34 * tr.c)
                let particleSize = (2.2 + 2.6 * tr.c) * (1 - 0.4 * progress)
                if burst.vocabulary {
                    FXShapes.vocabularyParticle(
                        g, kind: snap.config.vocabulary, world: snap.world,
                        at: point, size: particleSize * 1.6,
                        rotation: angle + progress * 5 * (tr.d > 0.5 ? 1 : -1),
                        alpha: fade * 0.9, mix: tr.e)
                } else {
                    FXShapes.dot(g, at: point, radius: particleSize * 0.7,
                                 color: snap.world.accent.mix(with: snap.world.tileFace, by: tr.e * 0.35),
                                 alpha: fade * 0.85)
                }
            }
        }
    }

    // MARK: Celebration

    /// The puzzle-complete wash: a slow full-field accent bloom underneath
    /// the staged vocabulary bursts (which live in the regular burst list).
    static func drawCelebration(_ snap: FXSnapshot, into context: GraphicsContext, size: CGSize) {
        guard snap.celebration > 0.01 else { return }
        let w = Double(size.width)
        let h = Double(size.height)
        let radius = max(w, h) * 0.85
        let center = CGPoint(x: w / 2, y: h * 0.42)
        let shimmer = 1 + 0.12 * sin(snap.rawTime * 2.1)
        var g = context
        g.blendMode = .plusLighter
        g.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                      width: radius * 2, height: radius * 2)),
               with: .radialGradient(
                Gradient(colors: [
                    snap.world.accent.opacity(0.11 * snap.celebration * shimmer),
                    snap.world.accent.opacity(0),
                ]),
                center: center, startRadius: 0, endRadius: radius))
    }
}
