import AVFAudio
import Foundation

/// Pure signal synthesis for Kern. Every sound in the game — the ambient bed,
/// selection notes, resolve chords, shimmers, thuds, flourishes — is computed
/// on device from the world's music recipe; no audio files ship in the bundle.
///
/// Everything here is deterministic given its inputs (randomness comes from a
/// seeded SplitMix64), synchronous, and isolation-free: buffers are freshly
/// allocated and returned `sending`, so callers may build them off the main
/// actor and hand them to the engine.
enum SFXGenerator {
    static let sampleRate = 44_100.0

    // MARK: - Envelope

    /// Classic ADSR evaluated at time `t` of a note lasting `duration`.
    /// Attack and decay are absolute seconds; release eats the tail of the
    /// note so the buffer always ends at silence.
    static func adsr(
        _ t: Double, attack: Double, decay: Double, sustain: Double,
        release: Double, duration: Double
    ) -> Double {
        guard t >= 0, t < duration else { return 0 }
        var level: Double
        if t < attack {
            level = t / max(attack, 0.0001)
        } else if t < attack + decay {
            let d = (t - attack) / max(decay, 0.0001)
            level = 1 + (sustain - 1) * d
        } else {
            level = sustain
        }
        let releaseStart = duration - release
        if t > releaseStart {
            level *= max(0, (duration - t) / max(release, 0.0001))
        }
        return level
    }

    // MARK: - One-shots

    /// A single melody note in the world's voice — the sound of one more tile
    /// joining the selection.
    static func note(
        midi: Int, voice: World.Voice, duration: Double = 0.55,
        velocity: Double = 0.62
    ) -> sending AVAudioPCMBuffer {
        let frames = frameCount(seconds: duration)
        let buffer = makeBuffer(frames: frames)
        writeNote(
            into: buffer, startFrame: 0, frequency: frequency(midi: midi),
            duration: duration, voice: voice, velocity: velocity, pan: 0,
            seed: UInt64(bitPattern: Int64(midi)) &* 0x9E37_79B9_7F4A_7C15)
        return buffer
    }

    /// The resolve chord for a found word: scale degrees stacked in thirds
    /// (which in pentatonic land come out beautifully quartal), gently rolled.
    /// More points voice the chord richer — more stacked notes plus a bass
    /// anchor an octave below the root.
    static func resolveChord(
        rootMidi: Int, scale: World.Scale, richness: Int, voice: World.Voice
    ) -> sending AVAudioPCMBuffer {
        let notes = max(3, min(7, richness))
        let duration = 1.7 + 0.16 * Double(notes)
        let frames = frameCount(seconds: duration)
        let buffer = makeBuffer(frames: frames)
        let strum = 0.02
        for i in 0..<notes {
            let midi = scale.midi(degree: 2 * i, root: rootMidi)
            let start = Int(Double(i) * strum * sampleRate)
            let pan = notes > 1 ? (Double(i) / Double(notes - 1) - 0.5) * 0.7 : 0
            writeNote(
                into: buffer, startFrame: start,
                frequency: frequency(midi: midi),
                duration: duration - Double(i) * strum - 0.01, voice: voice,
                velocity: 0.6 - 0.05 * Double(i), pan: pan,
                seed: UInt64(bitPattern: Int64(midi)) &+ 17)
        }
        if notes >= 4 {
            // A sustained bass root underneath the richer voicings.
            writeNote(
                into: buffer, startFrame: 0,
                frequency: frequency(midi: rootMidi - 12),
                duration: duration - 0.01, voice: .pad, velocity: 0.4, pan: 0,
                seed: 3)
        }
        normalize(buffer, to: 0.6)
        return buffer
    }

    /// The rare-resonance shimmer: a glassy cluster of high scale tones with a
    /// slow bloom and a gentle tremolo, spread wide across the stereo field.
    static func rareShimmer(
        rootMidi: Int, scale: World.Scale
    ) -> sending AVAudioPCMBuffer {
        let duration = 2.6
        let degrees = [0, 2, 4, 5, 7]
        struct Tone {
            let freq: Double
            let freq2: Double
            let tremPhase: Double
            let gainL: Double
            let gainR: Double
            let amp: Double
        }
        let tones = degrees.enumerated().map { i, degree in
            let f = frequency(midi: scale.midi(degree: degree, root: rootMidi + 24))
            let pan = (Double(i) / Double(degrees.count - 1) - 0.5) * 1.2
            let theta = (max(-1, min(1, pan)) + 1) / 2 * Double.pi / 2
            return Tone(
                freq: f, freq2: f * 3.001,
                tremPhase: Double(i) * 1.3,
                gainL: cos(theta), gainR: sin(theta),
                amp: 1 / (1 + 0.3 * Double(i)))
        }
        return synthesize(duration: duration, normalizeTo: 0.42) { t in
            var left = 0.0
            var right = 0.0
            let env = adsr(
                t, attack: 0.55, decay: 0.5, sustain: 0.7, release: 1.2,
                duration: duration)
            for tone in tones {
                let trem = 0.68 + 0.32 * sin(2 * .pi * 5.6 * t + tone.tremPhase)
                let s = (sin(2 * .pi * tone.freq * t)
                    + 0.12 * sin(2 * .pi * tone.freq2 * t)) * tone.amp * trem
                left += s * tone.gainL
                right += s * tone.gainR
            }
            return (left * env, right * env)
        }
    }

    /// A soft, non-judgmental thud for a rejected word: a small pitch-dropping
    /// sine knock with a felted noise tap, over in a quarter second.
    static func rejectionThud() -> sending AVAudioPCMBuffer {
        let duration = 0.3
        var phase = 0.0
        var lp = 0.0
        var rng = SplitMix(seed: 0xD00D)
        return synthesize(duration: duration, normalizeTo: 0.34) { t in
            let f = 62 + 96 * exp(-t / 0.045)
            phase += 2 * .pi * f / sampleRate
            let body = sin(phase) * exp(-t / 0.09)
            let noise = rng.unit() * 2 - 1
            lp += 0.12 * (noise - lp)
            let tap = lp * exp(-t / 0.02) * 0.8
            let edge = min(1, (duration - t) / 0.03)
            let s = (body + tap) * min(1, t / 0.003) * edge
            return (s, s)
        }
    }

    /// The completion flourish: an ascending run up the world's scale in its
    /// own voice, landing on a wide resolve chord with a sparkle on top.
    static func completionFlourish(
        rootMidi: Int, scale: World.Scale, voice: World.Voice, runLength: Int
    ) -> sending AVAudioPCMBuffer {
        let run = max(4, min(9, runLength))
        let stride = 0.088
        let chordAt = Double(run) * stride
        let duration = chordAt + 2.4
        let frames = frameCount(seconds: duration)
        let buffer = makeBuffer(frames: frames)
        for i in 0..<run {
            let midi = scale.midi(degree: i, root: rootMidi + 12)
            writeNote(
                into: buffer, startFrame: Int(Double(i) * stride * sampleRate),
                frequency: frequency(midi: midi), duration: 0.5, voice: voice,
                velocity: 0.34 + 0.24 * Double(i) / Double(run),
                pan: -0.4 + 0.8 * Double(i) / Double(run),
                seed: UInt64(i) &+ 101)
        }
        let chordStart = Int(chordAt * sampleRate)
        for i in 0..<5 {
            let midi = scale.midi(degree: 2 * i, root: rootMidi)
            writeNote(
                into: buffer, startFrame: chordStart,
                frequency: frequency(midi: midi), duration: 2.3, voice: voice,
                velocity: 0.5 - 0.04 * Double(i),
                pan: (Double(i) / 4 - 0.5) * 0.8, seed: UInt64(i) &+ 707)
        }
        writeNote(
            into: buffer, startFrame: chordStart,
            frequency: frequency(midi: scale.midi(degree: 0, root: rootMidi + 24)),
            duration: 2.2, voice: .pad, velocity: 0.22, pan: 0, seed: 9)
        writeNote(
            into: buffer, startFrame: chordStart,
            frequency: frequency(midi: rootMidi - 12), duration: 2.3,
            voice: .pad, velocity: 0.34, pan: 0, seed: 11)
        normalize(buffer, to: 0.62)
        return buffer
    }

    // MARK: - Ambient bed

    /// One bar of the world's ambient bed, built to loop natively: every
    /// sustained partial is snapped to a whole number of cycles per loop, so
    /// consecutive iterations (and swaps to a different chord) meet at a zero
    /// crossing and splice seamlessly. `step` walks the world's chord cycle;
    /// `energy` (0…1, from the player's streak) raises motif density, motif
    /// velocity, and pad brightness.
    static func ambientBed(
        root: Int, scale: World.Scale, voice: World.Voice, tempo: Double,
        energy: Double, step: Int
    ) -> sending AVAudioPCMBuffer {
        let clampedTempo = max(40, min(160, tempo))
        let e = max(0, min(1, energy))
        let frames = frameCount(seconds: 4 * 60 / clampedTempo)
        let loopSeconds = Double(frames) / sampleRate
        let buffer = makeBuffer(frames: frames)
        let data = buffer.floatChannelData!
        let left = data[0]
        let right = data[1]

        /// Frequency snapped to an integer number of cycles per loop; the
        /// worst case detune (half a cycle over one bar) is a few cents.
        func snap(_ f: Double) -> Double {
            max(1, (f * loopSeconds).rounded()) / loopSeconds
        }

        let cycle = scale.chordCycle
        let chord = cycle[((step % cycle.count) + cycle.count) % cycle.count]
        var seed = SplitMix(
            seed: 0x6B65_726E &+ UInt64(bitPattern: Int64(root)) &* 31
                &+ UInt64(scale.ordinal) &* 7919
                &+ UInt64(bitPattern: Int64(step)) &* 104_729)

        // Pad layer: chord tones plus a bass root, each a small stack of
        // snapped partials with a slow, per-tone breathing LFO. A snapped
        // near-unison detune (exactly one extra cycle per loop) gives every
        // tone a slow chorus beat that still loops perfectly.
        struct Partial {
            var phase: Double
            let inc: Double
            let amp: Double
            let gainL: Double
            let gainR: Double
            let lfoInc: Double
            var lfoPhase: Double
            let lfoDepth: Double
        }
        var partials: [Partial] = []
        let brightness2 = 0.16 + 0.2 * e
        let brightness3 = 0.045 + 0.09 * e
        var padTones: [(midi: Int, amp: Double, pan: Double)] = chord.enumerated()
            .map { i, degree in
                (scale.midi(degree: degree, root: root),
                 0.5 / Double(chord.count) * (1 - 0.12 * Double(i)),
                 (Double(i) / Double(max(1, chord.count - 1)) - 0.5) * 0.9)
            }
        padTones.append((scale.midi(degree: chord[0], root: root - 12), 0.34, 0))
        for tone in padTones {
            let f = frequency(midi: tone.midi)
            let theta = (max(-1, min(1, tone.pan)) + 1) / 2 * Double.pi / 2
            let gl = cos(theta)
            let gr = sin(theta)
            let lfoCycles = Double(1 + Int(seed.next() % 2))
            let lfoPhase0 = seed.unit() * 2 * .pi
            for (ratio, amp) in [
                (1.0, 1.0), (2.0, brightness2), (3.0, brightness3),
            ] {
                let snapped = snap(f * ratio)
                guard snapped < 16_000 else { continue }
                partials.append(Partial(
                    phase: 0, inc: 2 * .pi * snapped / sampleRate,
                    amp: tone.amp * amp, gainL: gl, gainR: gr,
                    lfoInc: 2 * .pi * lfoCycles / loopSeconds / sampleRate,
                    lfoPhase: lfoPhase0, lfoDepth: 0.12))
            }
            // Detuned unison: exactly one cycle per loop apart.
            let detuned = snap(f) + 1 / loopSeconds
            partials.append(Partial(
                phase: 0, inc: 2 * .pi * detuned / sampleRate,
                amp: tone.amp * 0.55, gainL: gr, gainR: gl,
                lfoInc: 2 * .pi / loopSeconds / sampleRate,
                lfoPhase: lfoPhase0 + 1.1, lfoDepth: 0.12))
        }
        if e > 0.55 {
            // Sparkle tone: a faint high octave that arrives with big streaks.
            let f = snap(frequency(midi: scale.midi(degree: chord[0], root: root + 24)))
            partials.append(Partial(
                phase: 0, inc: 2 * .pi * f / sampleRate, amp: 0.05 + 0.06 * e,
                gainL: 0.7, gainR: 0.7,
                lfoInc: 2 * .pi * 2 / loopSeconds / sampleRate,
                lfoPhase: 0.4, lfoDepth: 0.5))
        }
        for i in 0..<frames {
            var l = 0.0
            var r = 0.0
            for k in partials.indices {
                let lfo = 1 - partials[k].lfoDepth
                    + partials[k].lfoDepth * sin(partials[k].lfoPhase)
                let s = sin(partials[k].phase) * partials[k].amp * lfo
                l += s * partials[k].gainL
                r += s * partials[k].gainR
                partials[k].phase += partials[k].inc
                partials[k].lfoPhase += partials[k].lfoInc
            }
            left[i] += Float(l)
            right[i] += Float(r)
        }

        // Motif layer: a few melody-voice notes on the eighth-note grid.
        // Density and velocity ride the streak energy; the walk is seeded by
        // world and step, so a given bar is always the same bar.
        let slotCount = 8
        let slotDuration = loopSeconds / Double(slotCount)
        let noteCount = 1 + Int((e * 3).rounded())
        var usedSlots = Set<Int>()
        var degree = Int(seed.next() % 4)
        for _ in 0..<noteCount {
            let slot = Int(seed.next() % UInt64(slotCount))
            guard usedSlots.insert(slot).inserted else { continue }
            degree = max(0, min(9, degree + Int(seed.next() % 4) - 1))
            let start = Double(slot) * slotDuration
            let length = min(0.55, loopSeconds - start - 0.06)
            guard length > 0.12 else { continue }
            writeNote(
                into: buffer, startFrame: Int(start * sampleRate),
                frequency: frequency(midi: scale.midi(degree: degree, root: root + 12)),
                duration: length, voice: voice,
                velocity: 0.16 + 0.24 * e + 0.05 * seed.unit(),
                pan: seed.unit() - 0.5, seed: seed.next())
        }

        // Raised-cosine edge fades guarantee a clean splice even against
        // float residue; twelve milliseconds reads as breath, not a dip.
        let edgeFrames = min(frames / 4, Int(0.012 * sampleRate))
        for i in 0..<edgeFrames {
            let g = Float(0.5 - 0.5 * cos(.pi * Double(i) / Double(edgeFrames)))
            left[i] *= g
            right[i] *= g
            left[frames - 1 - i] *= g
            right[frames - 1 - i] *= g
        }
        normalize(buffer, to: 0.24 + 0.04 * e)
        return buffer
    }

    // MARK: - Voices

    /// The per-voice recipe: partial stack (ratios, relative amplitudes, and
    /// per-partial decay scaling), attack, and decay behavior. Partial
    /// amplitudes are normalized so a note's peak tracks its velocity.
    private struct Timbre {
        let partials: [(ratio: Double, amp: Double, decay: Double)]
        let attack: Double
        let tau: Double
        let percussive: Bool
        let click: Double

        init(
            partials: [(ratio: Double, amp: Double, decay: Double)],
            attack: Double, tau: Double, percussive: Bool, click: Double
        ) {
            let total = partials.reduce(0) { $0 + $1.amp }
            self.partials = partials.map { ($0.ratio, $0.amp / total, $0.decay) }
            self.attack = attack
            self.tau = tau
            self.percussive = percussive
            self.click = click
        }
    }

    private static func timbre(for voice: World.Voice) -> Timbre {
        switch voice {
        case .pad:
            // Slow-breathing warmth: strong fundamental, soft detuned unison,
            // little upper content — the sound of the room itself.
            Timbre(
                partials: [
                    (1, 1, 1), (1.004, 0.5, 1), (2, 0.3, 1), (3, 0.08, 1),
                ],
                attack: 0.06, tau: 1, percussive: false, click: 0)
        case .pluck:
            // A plucked string: instant attack, higher harmonics dying faster
            // than the fundamental (the Karplus lesson without the delay line).
            Timbre(
                partials: [
                    (1, 1, 1), (2, 0.45, 0.6), (3, 0.2, 0.42), (4, 0.09, 0.3),
                ],
                attack: 0.004, tau: 0.38, percussive: true, click: 0.05)
        case .felt:
            // Felt piano: soft hammer, warm fundamental, a whisper of
            // stretched inharmonicity, unhurried decay.
            Timbre(
                partials: [(1, 1, 1), (2, 0.2, 0.7), (2.997, 0.07, 0.5)],
                attack: 0.014, tau: 0.7, percussive: true, click: 0.02)
        case .mechanical:
            // Type-bar machinery: odd harmonics, a metallic non-integer
            // partial, a real click transient, and a tight stop.
            Timbre(
                partials: [
                    (1, 1, 1), (3, 0.38, 0.7), (5, 0.17, 0.5),
                    (2.757, 0.14, 0.4),
                ],
                attack: 0.002, tau: 0.22, percussive: true, click: 0.3)
        }
    }

    // MARK: - Rendering core

    /// Additively renders one note into an existing buffer. Percussive voices
    /// decay exponentially per partial; sustained voices ride the ADSR.
    private static func writeNote(
        into buffer: AVAudioPCMBuffer, startFrame: Int, frequency: Double,
        duration: Double, voice: World.Voice, velocity: Double, pan: Double,
        seed: UInt64
    ) {
        let total = Int(buffer.frameLength)
        guard startFrame >= 0, startFrame < total else { return }
        let frames = min(Int(duration * sampleRate), total - startFrame)
        guard frames > 16 else { return }
        let dur = Double(frames) / sampleRate
        let t = timbre(for: voice)
        let theta = (max(-1, min(1, pan)) + 1) / 2 * Double.pi / 2
        let gl = cos(theta) * velocity
        let gr = sin(theta) * velocity

        var phases: [Double] = []
        var incs: [Double] = []
        var envs: [Double] = []
        var decays: [Double] = []
        var amps: [Double] = []
        for p in t.partials {
            let f = frequency * p.ratio
            guard f < 17_500 else { continue }
            phases.append(0)
            incs.append(2 * .pi * f / sampleRate)
            envs.append(1)
            decays.append(
                t.percussive ? exp(-1 / (sampleRate * t.tau * p.decay)) : 1)
            amps.append(p.amp)
        }
        guard !phases.isEmpty else { return }

        var rng = SplitMix(seed: seed)
        let clickFrames = Int(0.003 * sampleRate)
        let data = buffer.floatChannelData!
        let left = data[0]
        let right = data[1]
        for i in 0..<frames {
            let time = Double(i) / sampleRate
            let base: Double = t.percussive
                ? min(1, time / t.attack)
                : adsr(
                    time, attack: t.attack, decay: 0.12 * dur, sustain: 0.82,
                    release: 0.3 * dur, duration: dur)
            var s = 0.0
            for k in phases.indices {
                s += sin(phases[k]) * amps[k] * envs[k]
                phases[k] += incs[k]
                envs[k] *= decays[k]
            }
            if t.click > 0, i < clickFrames {
                s += (rng.unit() * 2 - 1) * t.click
                    * (1 - Double(i) / Double(clickFrames))
            }
            let edge = min(1, (dur - time) / 0.03)
            let v = s * base * edge
            left[startFrame + i] += Float(v * gl)
            right[startFrame + i] += Float(v * gr)
        }
    }

    /// Builds a stereo buffer from a per-sample closure `t -> (left, right)`.
    private static func synthesize(
        duration: Double, normalizeTo peak: Double,
        _ sample: (Double) -> (Double, Double)
    ) -> AVAudioPCMBuffer {
        let frames = frameCount(seconds: duration)
        let buffer = makeBuffer(frames: frames)
        let data = buffer.floatChannelData!
        let left = data[0]
        let right = data[1]
        for i in 0..<frames {
            let (l, r) = sample(Double(i) / sampleRate)
            left[i] = Float(l)
            right[i] = Float(r)
        }
        normalize(buffer, to: peak)
        return buffer
    }

    private static func frameCount(seconds: Double) -> Int {
        max(16, Int((seconds * sampleRate).rounded()))
    }

    /// Fresh zeroed stereo float buffer. The standard 44.1 kHz format is
    /// always constructible, so the unwraps cannot fail in practice.
    private static func makeBuffer(frames: Int) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate, channels: 2)!
        let buffer = AVAudioPCMBuffer(
            pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))!
        buffer.frameLength = AVAudioFrameCount(frames)
        let data = buffer.floatChannelData!
        data[0].update(repeating: 0, count: frames)
        data[1].update(repeating: 0, count: frames)
        return buffer
    }

    /// Deterministically rescales the whole buffer to the requested peak.
    private static func normalize(_ buffer: AVAudioPCMBuffer, to peak: Double) {
        let frames = Int(buffer.frameLength)
        let data = buffer.floatChannelData!
        var maxAbs: Float = 0
        for channel in 0..<2 {
            let p = data[channel]
            for i in 0..<frames { maxAbs = max(maxAbs, abs(p[i])) }
        }
        guard maxAbs > 0.0001 else { return }
        let scale = Float(peak) / maxAbs
        for channel in 0..<2 {
            let p = data[channel]
            for i in 0..<frames { p[i] *= scale }
        }
    }

    static func frequency(midi: Int) -> Double {
        440 * pow(2, (Double(midi) - 69) / 12)
    }

    /// SplitMix64 — tiny, seedable, and identical on every device, which is
    /// what keeps "deterministic given inputs" true wherever noise is needed.
    struct SplitMix {
        private var state: UInt64

        init(seed: UInt64) { state = seed }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        /// Uniform in [0, 1).
        mutating func unit() -> Double {
            Double(next() >> 11) * 0x1.0p-53
        }
    }
}

// MARK: - Scale vocabulary

extension World.Scale {
    /// Semitone offsets from the root, one octave.
    var semitones: [Int] {
        switch self {
        case .majorPentatonic: [0, 2, 4, 7, 9]
        case .minorPentatonic: [0, 3, 5, 7, 10]
        case .dorian: [0, 2, 3, 5, 7, 9, 10]
        case .lydian: [0, 2, 4, 6, 7, 9, 11]
        case .hijaz: [0, 1, 4, 5, 7, 8, 10]
        }
    }

    /// MIDI note for a scale degree, wrapping upward into higher octaves —
    /// degree 0 is the root; walking past the scale's end climbs.
    func midi(degree: Int, root: Int) -> Int {
        let notes = semitones
        let d = max(0, degree)
        return root + 12 * (d / notes.count) + notes[d % notes.count]
    }

    /// The bed's four-bar harmonic cycle as scale-degree triads (indices into
    /// the scale, stacked in thirds by the caller's `midi(degree:)` walk).
    /// Every cycle leaves home, wanders, and returns richer.
    var chordCycle: [[Int]] {
        switch self {
        case .majorPentatonic: [[0, 2, 4], [1, 3, 5], [3, 5, 7], [0, 2, 4, 6]]
        case .minorPentatonic: [[0, 2, 4], [3, 5, 7], [1, 3, 5], [0, 2, 4, 6]]
        case .dorian: [[0, 2, 4], [3, 5, 7], [1, 3, 5], [4, 6, 8]]
        case .lydian: [[0, 2, 4], [1, 3, 5], [4, 6, 8], [0, 2, 4, 6]]
        case .hijaz: [[0, 2, 4], [1, 3, 5], [3, 5, 7], [0, 2, 4, 6]]
        }
    }

    /// Stable per-scale ordinal for deterministic seeding.
    var ordinal: Int {
        switch self {
        case .majorPentatonic: 0
        case .minorPentatonic: 1
        case .dorian: 2
        case .lydian: 3
        case .hijaz: 4
        }
    }
}
