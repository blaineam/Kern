import Foundation
import SwiftUI

/// One expanding ripple from screen center. `strength` scales with points.
struct FXPulse: Sendable {
    var start: Date
    var strength: Double
    var gentle: Bool

    static let duration: TimeInterval = 1.4
    static let gentleDuration: TimeInterval = 2.0
}

/// A radial particle burst. `vocabulary` bursts speak the world's ambient
/// shape language; plain bursts are accent-colored sparks.
struct FXBurst: Sendable {
    var start: Date
    /// Unit-space center (0…1 in both axes).
    var center: CGPoint
    var count: Int
    var seed: UInt64
    /// Reach as a fraction of the screen's smaller dimension.
    var scale: Double
    var vocabulary: Bool

    static let duration: TimeInterval = 1.4

    func activeParticleCount(at date: Date) -> Int {
        let elapsed = date.timeIntervalSince(start)
        return (elapsed >= 0 && elapsed < Self.duration) ? count : 0
    }
}

/// The world's rare-resonance signature moment; which one plays is decided
/// by the world at draw time, so state stays world-agnostic.
struct FXSetPiece: Sendable {
    var start: Date
    var seed: UInt64
}

/// Everything the scene remembers between frames. Pure value state mutated
/// only by gameplay events — the per-frame render never writes back, which
/// is what keeps the layer strictly expressive (and Swift 6 happy).
struct FXState: Sendable {
    var coherence = FXRamp(level: 0)
    var energy = FXRamp(level: 0)
    var flow: FXFlowClock
    var pulses: [FXPulse] = []
    var bursts: [FXBurst] = []
    var setPieces: [FXSetPiece] = []
    var rejectAt: Date?
    var celebrateAt: Date?
    var celebrateStrength: Double = 0
    var calm = false
    private var seedState: UInt64 = 0x4B65_726E_4658_0001  // "KernFX"

    init(now: Date = .now) {
        flow = FXFlowClock(rate: 1, at: now)
    }

    private mutating func nextSeed() -> UInt64 {
        seedState = FXMath.hash64(seedState)
        return seedState
    }

    /// Reduce Motion becalms the field: half the particles, roughly a third
    /// of the speed, and no set pieces or bursts — just gentle pulses.
    mutating func setCalm(_ newCalm: Bool, at now: Date) {
        guard newCalm != calm else { return }
        calm = newCalm
        if calm {
            bursts.removeAll()
            setPieces.removeAll()
        }
        retargetFlow(at: now, over: 0.8)
    }

    private mutating func retargetFlow(at now: Date, over duration: TimeInterval) {
        let base = calm ? 0.35 : 1.0
        flow.setRate(base * (1 + 0.35 * energy.target), at: now, over: duration)
    }

    mutating func handle(_ event: WordEvent, at now: Date) {
        prune(before: now)
        switch event {
        case .selectionChanged(let length):
            coherence.retarget(FXMath.clamp01(Double(length) / 8), at: now, over: 0.45)

        case .wordFound(_, let points, let resonance):
            let strength = FXMath.clamp01(0.35 + Double(points) / 45)
            pulses.append(FXPulse(start: now, strength: strength, gentle: calm))
            guard !calm else {
                // Becalmed: resonance still earns one extra gentle pulse.
                if resonance != nil {
                    pulses.append(FXPulse(start: now.addingTimeInterval(0.25), strength: 1, gentle: true))
                }
                return
            }
            bursts.append(FXBurst(
                start: now, center: CGPoint(x: 0.5, y: 0.5),
                count: 12 + Int(strength * 10), seed: nextSeed(),
                scale: 0.26 + 0.20 * strength, vocabulary: false))
            switch resonance {
            case .common:
                bursts.append(FXBurst(
                    start: now.addingTimeInterval(0.08), center: CGPoint(x: 0.5, y: 0.5),
                    count: 22, seed: nextSeed(), scale: 0.42, vocabulary: true))
            case .rare:
                if setPieces.count >= 2 { setPieces.removeFirst() }
                setPieces.append(FXSetPiece(start: now, seed: nextSeed()))
            case nil:
                break
            }

        case .wordRejected:
            rejectAt = now

        case .streakChanged(let streak):
            energy.retarget(FXMath.clamp01(Double(streak) / 8), at: now, over: 1.1)
            retargetFlow(at: now, over: 1.1)

        case .puzzleComplete(let score):
            let strength = FXMath.clamp01(Double(score) / 1100)
            celebrateAt = now
            celebrateStrength = 0.5 + 0.5 * strength
            pulses.append(FXPulse(start: now, strength: 1, gentle: calm))
            guard !calm else { return }
            pulses.append(FXPulse(start: now.addingTimeInterval(0.5), strength: 0.8, gentle: false))
            let volleys = 3 + Int(strength * 3)
            for volley in 0..<volleys {
                let seed = nextSeed()
                let traits = FXTraits(index: volley, seed: seed)
                bursts.append(FXBurst(
                    start: now.addingTimeInterval(Double(volley) * 0.28),
                    center: CGPoint(x: 0.15 + 0.7 * traits.a, y: 0.18 + 0.5 * traits.b),
                    count: 16, seed: seed, scale: 0.30, vocabulary: true))
            }
        }
    }

    /// Drop finished effects so arrays stay tiny; called on every event.
    mutating func prune(before now: Date) {
        pulses.removeAll { now.timeIntervalSince($0.start) > FXPulse.gentleDuration + 0.6 }
        bursts.removeAll { now.timeIntervalSince($0.start) > FXBurst.duration + 2.2 }
        setPieces.removeAll { now.timeIntervalSince($0.start) > 4.5 }
        if let reject = rejectAt, now.timeIntervalSince(reject) > 1 { rejectAt = nil }
        if let celebrate = celebrateAt, now.timeIntervalSince(celebrate) > 6 { celebrateAt = nil }
        if pulses.count > 6 { pulses.removeFirst(pulses.count - 6) }
        if bursts.count > 6 { bursts.removeFirst(bursts.count - 6) }
    }
}

/// A per-frame snapshot: the state evaluated at one timeline date, handed to
/// the renderer as plain values so the draw pass never touches live state.
struct FXSnapshot {
    let world: World
    let config: WorldFXConfig
    let now: Date
    /// Wall time — phases, twinkles, and rhythmic dressing run on this.
    let rawTime: Double
    /// Warped time — travel motion runs on this so streak energy and
    /// becalming change speed without teleporting anything.
    let flowTime: Double
    let coherence: Double
    let energy: Double
    let celebration: Double
    let rejectDip: Double
    let calm: Bool
    let pulses: [FXPulse]
    let bursts: [FXBurst]
    let setPieces: [FXSetPiece]

    init(world: World, config: WorldFXConfig, state: FXState, now: Date) {
        self.world = world
        self.config = config
        self.now = now
        rawTime = now.timeIntervalSinceReferenceDate
        flowTime = state.flow.time(at: now)
        coherence = state.coherence.value(at: now)

        var celebrationLevel = 0.0
        if let celebrate = state.celebrateAt {
            let elapsed = now.timeIntervalSince(celebrate)
            if elapsed >= 0 && elapsed < 5 {
                let rise = FXMath.smoothstep(elapsed / 0.6)
                let fall = 1 - FXMath.smoothstep((elapsed - 0.6) / 4.4)
                celebrationLevel = state.celebrateStrength * min(rise, fall)
            }
        }
        celebration = celebrationLevel
        energy = min(1, state.energy.value(at: now) + 0.7 * celebrationLevel)

        var dip = 0.0
        if let reject = state.rejectAt {
            let elapsed = now.timeIntervalSince(reject)
            if elapsed >= 0 && elapsed < 0.38 {
                dip = sin(elapsed / 0.38 * .pi) * (state.calm ? 0.5 : 1)
            }
        }
        rejectDip = dip
        calm = state.calm
        pulses = state.pulses
        bursts = state.bursts
        setPieces = state.setPieces
    }
}
