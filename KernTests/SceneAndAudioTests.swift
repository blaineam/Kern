import AVFAudio
import Foundation
import Testing
@testable import Kern

@Suite struct FXMathTests {
    @Test func easingCurvesHitTheirEndpointsAndClamp() {
        let curves: [(Double) -> Double] = [FXMath.smoothstep, FXMath.easeOutCubic, FXMath.easeOutBack]
        for f in curves {
            #expect(abs(f(0)) < 1e-12)
            #expect(abs(f(1) - 1) < 1e-12)
            #expect(abs(f(-3)) < 1e-12, "inputs below 0 clamp")
            #expect(abs(f(7) - 1) < 1e-12, "inputs above 1 clamp")
        }
        #expect(FXMath.smoothstep(0.5) == 0.5)
        #expect((0..<20).allSatisfy { FXMath.smoothstep(Double($0) / 20) < FXMath.smoothstep(Double($0 + 1) / 20) })
        #expect((1..<10).contains { FXMath.easeOutBack(Double($0) / 10) > 1 }, "the stamp overshoots")
        #expect(FXMath.bell(0.5) == 1)
        #expect(FXMath.edgeFade(0) == 0 && FXMath.edgeFade(0.5) == 1)
        #expect(FXMath.fract(-0.25) == 0.75)
        #expect(FXMath.lerp(2, 6, 0.25) == 3)
    }

    @Test func traitsAreDeterministicAndInUnitRange() {
        let a = FXTraits(index: 3, seed: 42), b = FXTraits(index: 3, seed: 42), c = FXTraits(index: 4, seed: 42)
        #expect([a.a, a.b, a.c, a.d, a.e, a.f] == [b.a, b.b, b.c, b.d, b.e, b.f])
        #expect([a.a, a.b, a.c] != [c.a, c.b, c.c])
        #expect([a.a, a.b, a.c, a.d, a.e, a.f].allSatisfy { (0...1).contains($0) })
    }

    @Test func rampEasesBetweenTargets() {
        let t0 = Date(timeIntervalSinceReferenceDate: 1_000)
        var ramp = FXRamp(level: 0.2)
        #expect(ramp.value(at: t0) == 0.2)
        ramp.retarget(1, at: t0, over: 2)
        #expect(ramp.value(at: t0) == 0.2)
        #expect(abs(ramp.value(at: t0 + 1) - 0.6) < 1e-9, "midpoint of a smoothstep ramp")
        #expect(ramp.value(at: t0 + 5) == 1)
        // Retargeting mid-flight starts from where it currently is — no jump.
        let mid = ramp.value(at: t0 + 0.5)
        ramp.retarget(0, at: t0 + 0.5, over: 1)
        #expect(ramp.value(at: t0 + 0.5) == mid)
    }

    @Test func flowClockIsContinuousAndIntegratesTheRate() {
        let t0 = Date(timeIntervalSinceReferenceDate: 5_000)
        var clock = FXFlowClock(rate: 1, at: t0)
        #expect(abs(clock.time(at: t0 + 10) - 10) < 1e-9)
        let before = clock.time(at: t0 + 10)
        clock.setRate(3, at: t0 + 10, over: 2)
        #expect(abs(clock.time(at: t0 + 10) - before) < 1e-9, "a rate change must never jump time")
        // Ramp 1→3 over 2s by smoothstep integrates to 2·(1+3)/2 = 4; then 3/s.
        #expect(abs(clock.time(at: t0 + 12) - (before + 4)) < 1e-9)
        #expect(abs(clock.time(at: t0 + 14) - (before + 10)) < 1e-9)
        var last = clock.time(at: t0)
        for step in 1...200 {
            let now = clock.time(at: t0 + Double(step) * 0.1)
            #expect(now >= last, "warped time must never run backwards")
            last = now
        }
    }
}

@Suite struct FXStateTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 10_000)

    @Test func wordFoundPulsesAndBurstsAndRareAddsASetPiece() {
        var fx = FXState(now: t0)
        fx.handle(.wordFound(word: "cat", points: 1, resonance: nil), at: t0)
        #expect(fx.pulses.count == 1)
        #expect(fx.bursts.count == 1)
        fx.handle(.wordFound(word: "reef", points: 1, resonance: .common), at: t0)
        #expect(fx.bursts.count == 3, "common resonance adds a vocabulary burst")
        #expect(fx.bursts.last?.vocabulary == true)
        fx.handle(.wordFound(word: "kraken", points: 3, resonance: .rare), at: t0)
        #expect(fx.setPieces.count == 1)
    }

    @Test func pruneDropsExpiredEffectsAndCapsArrays() {
        var fx = FXState(now: t0)
        for i in 0..<10 {
            fx.handle(.wordFound(word: "w", points: 2, resonance: nil), at: t0 + Double(i) * 0.01)
        }
        fx.prune(before: t0 + 0.1)
        #expect(fx.pulses.count == 6 && fx.bursts.count == 6, "live effects are capped at six")
        fx.handle(.wordRejected, at: t0 + 1)
        #expect(fx.rejectAt != nil)
        fx.prune(before: t0 + 60)
        #expect(fx.pulses.isEmpty && fx.bursts.isEmpty && fx.setPieces.isEmpty)
        #expect(fx.rejectAt == nil)
    }

    @Test func calmModeIsGentle() {
        var fx = FXState(now: t0)
        fx.handle(.wordFound(word: "a", points: 1, resonance: .rare), at: t0)
        fx.setCalm(true, at: t0)
        #expect(fx.bursts.isEmpty && fx.setPieces.isEmpty, "becalming clears bursts and set pieces")
        fx.handle(.wordFound(word: "b", points: 1, resonance: .rare), at: t0 + 0.1)
        #expect(fx.bursts.isEmpty && fx.setPieces.isEmpty)
        #expect(fx.pulses.suffix(2).allSatisfy { $0.gentle })
        fx.handle(.puzzleComplete(score: 11_000), at: t0 + 0.2)
        #expect(fx.bursts.isEmpty)
        #expect(fx.celebrateAt != nil)
    }

    @Test func completionCelebratesInVolleys() {
        var fx = FXState(now: t0)
        fx.handle(.puzzleComplete(score: 11_000), at: t0)
        #expect(fx.celebrateStrength == 1)
        #expect(fx.bursts.count == 6)
        fx.handle(.streakChanged(8), at: t0)
        #expect(fx.energy.target == 1)
    }
}

@Suite struct SFXGeneratorTests {
    private func samples(_ buffer: AVAudioPCMBuffer) -> [Float] {
        let n = Int(buffer.frameLength)
        let data = buffer.floatChannelData!
        return Array(UnsafeBufferPointer(start: data[0], count: n))
            + Array(UnsafeBufferPointer(start: data[1], count: n))
    }

    @Test func equalTemperamentTuning() {
        #expect(SFXGenerator.frequency(midi: 69) == 440)
        #expect(abs(SFXGenerator.frequency(midi: 81) - 880) < 1e-9)
        #expect(abs(SFXGenerator.frequency(midi: 60) - 261.6255653) < 1e-6)
    }

    @Test func adsrStaysInBoundsAndEndsSilent() {
        let d = 1.0
        func env(_ t: Double) -> Double {
            SFXGenerator.adsr(t, attack: 0.1, decay: 0.2, sustain: 0.6, release: 0.3, duration: d)
        }
        #expect(env(-0.1) == 0 && env(d) == 0)
        #expect(abs(env(0.1) - 1) < 1e-9, "peak at the end of attack")
        #expect(abs(env(0.5) - 0.6) < 1e-9, "sustain level")
        #expect(env(0.99) < 0.05, "release fades toward silence")
        #expect(stride(from: 0, to: d, by: 0.01).allSatisfy { (0...1).contains(env($0)) })
    }

    @Test func splitMixIsDeterministicAndUnitBounded() {
        var a = SFXGenerator.SplitMix(seed: 9), b = SFXGenerator.SplitMix(seed: 9)
        let xs = (0..<100).map { _ in a.unit() }
        #expect(xs == (0..<100).map { _ in b.unit() })
        #expect(xs.allSatisfy { $0 >= 0 && $0 < 1 })
        #expect(Set(xs).count == 100)
    }

    @Test func scalesWalkUpwardThroughOctaves() {
        let s = World.Scale.majorPentatonic
        #expect(s.midi(degree: 0, root: 60) == 60)
        #expect(s.midi(degree: 5, root: 60) == 72)
        #expect(s.midi(degree: -2, root: 60) == 60, "negative degrees clamp to the root")
        for scale in [World.Scale.majorPentatonic, .minorPentatonic, .dorian, .lydian, .hijaz] {
            let notes = (0..<15).map { scale.midi(degree: $0, root: 48) }
            #expect(zip(notes, notes.dropFirst()).allSatisfy { $0 < $1 })
        }
    }

    @Test func buffersAreDeterministicNonSilentAndNormalized() {
        let a = samples(SFXGenerator.rejectionThud())
        let b = samples(SFXGenerator.rejectionThud())
        #expect(a == b, "same inputs must render identical audio")
        #expect(abs((a.map(abs).max() ?? 0) - 0.34) < 1e-4)

        let chord = samples(SFXGenerator.resolveChord(rootMidi: 60, scale: .dorian, richness: 5, voice: .pluck))
        #expect(abs((chord.map(abs).max() ?? 0) - 0.6) < 1e-4)
        #expect(chord.allSatisfy { $0.isFinite })

        let note = SFXGenerator.note(midi: 64, voice: .felt, duration: 0.5)
        #expect(note.frameLength == AVAudioFrameCount((0.5 * SFXGenerator.sampleRate).rounded()))
        #expect(samples(note).contains { abs($0) > 0.01 })
    }
}
