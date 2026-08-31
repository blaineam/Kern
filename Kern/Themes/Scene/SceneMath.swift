import Foundation
import SwiftUI

/// Pure math the scene layer leans on. The ambient field is a *function of
/// time* — every particle's position derives from a deterministic hash plus
/// the timeline date — so nothing needs per-frame mutable state to stay
/// smooth, and a dropped frame can never desynchronize the world.
enum FXMath {
    /// SplitMix64 — cheap, well-distributed, allocation-free.
    static func hash64(_ x: UInt64) -> UInt64 {
        var z = x &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    static func fract(_ x: Double) -> Double { x - x.rounded(.down) }

    static func clamp01(_ x: Double) -> Double { min(1, max(0, x)) }

    static func lerp(_ a: Double, _ b: Double, _ u: Double) -> Double { a + (b - a) * u }

    static func smoothstep(_ u: Double) -> Double {
        let c = clamp01(u)
        return c * c * (3 - 2 * c)
    }

    static func easeOutCubic(_ u: Double) -> Double {
        let inv = 1 - clamp01(u)
        return 1 - inv * inv * inv
    }

    /// Overshoots slightly before settling — the colophon stamp's thump.
    static func easeOutBack(_ u: Double) -> Double {
        let c = clamp01(u)
        let k = 1.70158
        let x = c - 1
        return 1 + x * x * ((k + 1) * x + k)
    }

    /// 0 → 1 → 0 over the unit interval; the default lifetime envelope.
    static func bell(_ u: Double) -> Double { sin(clamp01(u) * .pi) }

    /// Fade near both ends of a wrap cycle so particles never pop at edges.
    static func edgeFade(_ cycle: Double, sharpness: Double = 8) -> Double {
        clamp01(min(cycle, 1 - cycle) * sharpness)
    }
}

/// Six stable pseudo-random traits for particle `index` under `seed`.
/// Identical every frame, so a particle's whole life is reproducible.
struct FXTraits: Sendable {
    let a: Double
    let b: Double
    let c: Double
    let d: Double
    let e: Double
    let f: Double

    init(index: Int, seed: UInt64) {
        let h1 = FXMath.hash64(seed &+ UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15)
        let h2 = FXMath.hash64(h1)
        func unit(_ h: UInt64, _ shift: Int) -> Double {
            Double((h >> UInt64(shift)) & 0xFFFF) / 65535.0
        }
        a = unit(h1, 0)
        b = unit(h1, 16)
        c = unit(h1, 32)
        d = unit(h1, 48)
        e = unit(h2, 0)
        f = unit(h2, 16)
    }
}

/// A scalar that eases between targets as a function of wall time —
/// retarget it on an event, read it on any frame, no per-frame stepping.
struct FXRamp: Sendable {
    var from: Double
    var to: Double
    var start: Date
    var duration: TimeInterval

    init(level: Double) {
        from = level
        to = level
        start = .distantPast
        duration = 0.01
    }

    var target: Double { to }

    func value(at date: Date) -> Double {
        let elapsed = date.timeIntervalSince(start)
        guard elapsed < duration else { return to }
        guard elapsed > 0 else { return from }
        return from + (to - from) * FXMath.smoothstep(elapsed / duration)
    }

    mutating func retarget(_ level: Double, at date: Date, over newDuration: TimeInterval) {
        from = value(at: date)
        to = level
        start = date
        duration = max(newDuration, 0.01)
    }
}

/// Warped time whose rate can ramp (streak energy, reduce-motion becalming)
/// without ever jumping particle positions: the ramp is integrated in closed
/// form, so `time(at:)` is continuous through every rate change.
struct FXFlowClock: Sendable {
    private var accumulated: Double
    private var anchor: Date
    private var rate: FXRamp

    init(rate: Double, at date: Date) {
        accumulated = 0
        anchor = date
        self.rate = FXRamp(level: rate)
    }

    func time(at date: Date) -> Double {
        accumulated + Self.integral(of: rate, from: anchor, to: date)
    }

    mutating func setRate(_ newRate: Double, at date: Date, over duration: TimeInterval) {
        accumulated = time(at: date)
        anchor = date
        rate.retarget(newRate, at: date, over: duration)
    }

    /// ∫ ramp.value over [a, b]. The smoothstep segment integrates to
    /// u³ − u⁴/2, so the whole thing stays a handful of multiplies.
    private static func integral(of ramp: FXRamp, from a: Date, to b: Date) -> Double {
        let ta = a.timeIntervalSinceReferenceDate
        let tb = b.timeIntervalSinceReferenceDate
        guard tb > ta else { return 0 }
        let s = ramp.start.timeIntervalSinceReferenceDate
        let d = max(ramp.duration, 0.0001)
        var total = 0.0
        let preEnd = min(tb, s)
        if preEnd > ta { total += (preEnd - ta) * ramp.from }
        let inA = max(ta, s)
        let inB = min(tb, s + d)
        if inB > inA {
            func si(_ u: Double) -> Double { u * u * u - u * u * u * u / 2 }
            let u0 = (inA - s) / d
            let u1 = (inB - s) / d
            total += (inB - inA) * ramp.from + (ramp.to - ramp.from) * d * (si(u1) - si(u0))
        }
        let postStart = max(ta, s + d)
        if tb > postStart { total += (tb - postStart) * ramp.to }
        return total
    }
}
