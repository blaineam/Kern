import AVFAudio
import Foundation
import Testing
@testable import Kern

/// Offline renders of every cue the game can make. The generator is pure
/// (seeded noise, no clock), so each cue must render the same bytes twice,
/// carry real signal, stay finite and sit exactly at its normalized peak.
@Suite struct SFXCueTests {
    private static let voices: [World.Voice] = [.pad, .pluck, .felt, .mechanical]
    private static let scales: [World.Scale] = [.majorPentatonic, .minorPentatonic, .dorian, .lydian, .hijaz]

    private func samples(_ buffer: AVAudioPCMBuffer) -> [Float] {
        let n = Int(buffer.frameLength)
        let data = buffer.floatChannelData!
        return Array(UnsafeBufferPointer(start: data[0], count: n))
            + Array(UnsafeBufferPointer(start: data[1], count: n))
    }

    /// FNV-1a over the sample bit patterns: a stable fingerprint of a render.
    private func fingerprint(_ buffer: AVAudioPCMBuffer) -> UInt64 {
        samples(buffer).reduce(0xcbf2_9ce4_8422_2325 as UInt64) { hash, sample in
            (hash ^ UInt64(sample.bitPattern)) &* 0x100_0000_01b3
        }
    }

    private func peak(_ buffer: AVAudioPCMBuffer) -> Float { samples(buffer).map(abs).max() ?? 0 }

    private func expectSound(
        _ make: () -> AVAudioPCMBuffer, peak expected: Double? = nil, deterministic: Bool = false,
        _ what: String, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        // Debug-build synthesis is slow, so the render-twice determinism proof
        // runs on representative cues and the wide sweeps render once.
        let a = make()
        let s = samples(a)
        #expect(s.allSatisfy { $0.isFinite }, "\(what): finite", sourceLocation: sourceLocation)
        #expect(peak(a) > 0.01, "\(what): not silent", sourceLocation: sourceLocation)
        #expect(peak(a) <= 1, "\(what): bounded", sourceLocation: sourceLocation)
        if deterministic {
            #expect(fingerprint(a) == fingerprint(make()), "\(what): deterministic", sourceLocation: sourceLocation)
        }
        #expect(a.format.channelCount == 2, "\(what): stereo", sourceLocation: sourceLocation)
        #expect(a.format.sampleRate == SFXGenerator.sampleRate, sourceLocation: sourceLocation)
        if let expected {
            #expect(abs(Double(peak(a)) - expected) < 1e-3, "\(what): peak", sourceLocation: sourceLocation)
        }
    }

    @Test func notesRenderInEveryVoiceAndAcrossTheRange() {
        var prints = Set<UInt64>()
        for voice in Self.voices {
            for midi in [36, 60, 72, 96] {
                expectSound({ SFXGenerator.note(midi: midi, voice: voice) }, deterministic: true, "note \(midi) \(voice)")
                prints.insert(fingerprint(SFXGenerator.note(midi: midi, voice: voice)))
            }
        }
        #expect(prints.count == Self.voices.count * 4, "every voice and pitch sounds different")
    }

    @Test func chordsRenderForEveryScaleAndVoiceAndClampRichness() {
        for (i, scale) in Self.scales.enumerated() {
            for voice in Self.voices {
                expectSound(
                    { SFXGenerator.resolveChord(rootMidi: 57, scale: scale, richness: 3 + i % 5, voice: voice) },
                    peak: 0.6, deterministic: i == 0, "chord \(scale) \(voice)")
            }
        }
        // Richness is clamped to 3...7 voices: out-of-range asks equal the edge.
        let low = SFXGenerator.resolveChord(rootMidi: 57, scale: .dorian, richness: 0, voice: .pluck)
        let three = SFXGenerator.resolveChord(rootMidi: 57, scale: .dorian, richness: 3, voice: .pluck)
        let high = SFXGenerator.resolveChord(rootMidi: 57, scale: .dorian, richness: 99, voice: .pluck)
        let seven = SFXGenerator.resolveChord(rootMidi: 57, scale: .dorian, richness: 7, voice: .pluck)
        #expect(fingerprint(low) == fingerprint(three))
        #expect(fingerprint(high) == fingerprint(seven))
        #expect(fingerprint(three) != fingerprint(seven))
        #expect(seven.frameLength > three.frameLength, "a richer chord rings longer")
    }

    @Test func shimmersAndThudRenderAtTheirPeaks() {
        for scale in Self.scales {
            expectSound({ SFXGenerator.rareShimmer(rootMidi: 52, scale: scale) }, peak: 0.42, deterministic: true, "shimmer \(scale)")
        }
        expectSound({ SFXGenerator.rejectionThud() }, peak: 0.34, deterministic: true, "thud")
    }

    @Test func flourishesRunLongerThePlayerScoredHigherAndClamp() {
        for (i, scale) in Self.scales.enumerated() {
            let voice = Self.voices[i % Self.voices.count]
            expectSound(
                { SFXGenerator.completionFlourish(rootMidi: 50, scale: scale, voice: voice, runLength: 6) },
                peak: 0.62, deterministic: i == 0, "flourish \(scale) \(voice)")
        }
        func render(_ run: Int) -> AVAudioPCMBuffer {
            SFXGenerator.completionFlourish(rootMidi: 50, scale: .lydian, voice: .felt, runLength: run)
        }
        #expect(fingerprint(render(1)) == fingerprint(render(4)), "short runs clamp up to four")
        #expect(fingerprint(render(40)) == fingerprint(render(9)), "long runs clamp down to nine")
        #expect(render(9).frameLength > render(4).frameLength)
    }

    @Test func everyWorldsBedRenders() {
        for world in WorldCatalog.all {
            expectSound(
                {
                    SFXGenerator.ambientBed(
                        root: world.musicRoot, scale: world.musicScale, voice: world.melodyVoice,
                        tempo: world.tempo, energy: 0.5, step: 0)
                },
                peak: 0.26, deterministic: world.id == .ocean, "bed \(world.id)")
        }
    }

    @Test func aBedRendersOnEveryStepOfItsChordCycleAtBothEnergyExtremes() {
        for step in 0..<4 {
            for energy in [0.0, 1.0] {
                expectSound(
                    {
                        SFXGenerator.ambientBed(
                            root: 55, scale: .dorian, voice: .pluck, tempo: 120, energy: energy, step: step)
                    },
                    peak: 0.24 + 0.04 * energy, "bed step \(step) energy \(energy)")
            }
        }
    }

    @Test func aBedIsOneBarAtTheWorldsTempoAndTheStepsDiffer() {
        let sr = SFXGenerator.sampleRate
        func bed(tempo: Double, energy: Double = 0.5, step: Int = 0) -> AVAudioPCMBuffer {
            SFXGenerator.ambientBed(
                root: 50, scale: .dorian, voice: .pad, tempo: tempo, energy: energy, step: step)
        }
        let bar = bed(tempo: 60)
        #expect(abs(Int(bar.frameLength) - Int(4 * sr)) <= 1, "four beats at 60 bpm")
        #expect(abs(Int(bed(tempo: 120).frameLength) - Int(2 * sr)) <= 1)
        #expect(bed(tempo: 5).frameLength == bed(tempo: 40).frameLength, "tempo clamps up to 40")
        #expect(bed(tempo: 900).frameLength == bed(tempo: 160).frameLength, "tempo clamps down to 160")
        #expect(fingerprint(bed(tempo: 60, energy: -3)) == fingerprint(bed(tempo: 60, energy: 0)))
        #expect(fingerprint(bed(tempo: 60, energy: 9)) == fingerprint(bed(tempo: 60, energy: 1)))
        #expect(fingerprint(bed(tempo: 60, step: 0)) != fingerprint(bed(tempo: 60, step: 1)),
                "each bar advances the chord cycle")
        #expect(fingerprint(bed(tempo: 60, energy: 0)) != fingerprint(bed(tempo: 60, energy: 1)))
    }
}
