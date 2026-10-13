import AVFAudio
import Foundation
import Observation

/// The generative music director. Owns one AVAudioEngine whose graph is built
/// once and never edited while rendering (hot graph edits crackle): a bed
/// player looping the world's ambient bar, plus a small pool of one-shot
/// players for gameplay sounds.
///
/// The bed is a natively-looping buffer regenerated off the main thread for
/// every bar — each bar advances the world's chord cycle — and swapped in only
/// at loop boundaries. Changing worlds rides the same mechanism: the next
/// rendered bar simply follows the new recipe, so the transition lands on a
/// bar line instead of tearing the graph.
///
/// Listens to `EventBus.shared` (the one-way expressive bus) and answers each
/// gameplay event musically; it never influences play.
@MainActor
final class MusicEngine {
    static let shared = MusicEngine()

    // MARK: - Public API

    /// Begins (or re-targets) the music for a world. Safe to call repeatedly;
    /// calling with a new world schedules a boundary-aligned handover.
    func start(world: World) {
        let changed = self.world?.id != world.id
        self.world = world
        guard anyAudio else { return }
        armBusIfNeeded()
        if !engine.isRunning || currentBed == nil {
            startPlayback()
        } else if changed {
            // Ease the arrival: a fresh world greets you calmly.
            energy = min(energy, 0.3)
            bedStep = 0
            pendingBed = nil
            requestBedRender(step: 0)
        }
    }

    /// Stops all playback and forgets the current world.
    func stop() {
        world = nil
        stopPlayback()
    }

    /// Enables or disables music, persisted to UserDefaults
    /// ("kern.music.enabled", default true). Disabling stops playback but
    /// remembers the world so re-enabling resumes in place.
    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        if enabled || sfxEnabled {
            if let world, !engine.isRunning || currentBed == nil { start(world: world) }
            bedPlayer.volume = bedVolume
        } else {
            stopPlayback()
        }
    }

    /// The second dial: word plucks, chords, shimmers, thuds — persisted to
    /// "kern.sfx.enabled". Independent of the ambient bed.
    func setSFXEnabled(_ enabled: Bool) {
        guard enabled != sfxEnabled else { return }
        sfxEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.sfxKey)
        if !anyAudio {
            stopPlayback()
        } else if let world, !engine.isRunning || currentBed == nil {
            start(world: world)
        }
    }

    private(set) var isEnabled: Bool
    private(set) var sfxEnabled: Bool
    /// The engine runs when EITHER dial is on; music-off just mutes the bed.
    private var anyAudio: Bool { isEnabled || sfxEnabled }

    // MARK: - Lifecycle (driven by AudioSessionSetup)

    /// App resigned active: hold the engine without tearing anything down.
    func pauseForLifecycle() {
        guard engine.isRunning else { return }
        engine.pause()
    }

    /// App became active (or an interruption ended): resume where we left off,
    /// or rebuild the schedule chain if the system stopped us outright.
    func resumeFromLifecycle() {
        guard anyAudio, world != nil, graphBuilt else { return }
        if !engine.isRunning {
            do { try engine.start() } catch { return }
        }
        if !bedPlayer.isPlaying { startPlayback() }
    }

    // MARK: - Engine plumbing

    /// Internal (not private) so tests can post configuration changes at it.
    let engine = AVAudioEngine()
    var isEngineRunning: Bool { engine.isRunning }
    private let bedPlayer = AVAudioPlayerNode()
    private let sfxPool: [AVAudioPlayerNode]
    private var sfxCursor = 0
    private var graphBuilt = false

    private var world: World?
    /// Streak-driven intensity in 0…1: raises motif density and velocity and
    /// pad brightness in the next rendered bar, and bed volume immediately.
    private(set) var energy = 0.0
    private(set) var bedStep = 0
    private(set) var currentBed: AVAudioPCMBuffer?
    private(set) var pendingBed: AVAudioPCMBuffer?
    private var renderInFlight = false
    /// Bumped whenever the schedule chain restarts; stale boundary callbacks
    /// and stale renders check it and bow out.
    private(set) var chainID = 0
    private var renderGen = 0

    private var sfxCache: [SFXKey: AVAudioPCMBuffer] = [:]

    private static let enabledKey = "kern.music.enabled"
    private static let sfxKey = "kern.sfx.enabled"

    private init() {
        sfxPool = (0..<6).map { _ in AVAudioPlayerNode() }
        UserDefaults.standard.register(defaults: [Self.enabledKey: true, Self.sfxKey: true])
        isEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        sfxEnabled = UserDefaults.standard.bool(forKey: Self.sfxKey)
        // Route/hardware changes stop the engine out from under us; rebuild
        // the chain rather than play on silently.
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine,
            queue: nil
        ) { _ in
            Task { @MainActor in
                let engine = MusicEngine.shared
                guard engine.anyAudio, engine.world != nil else { return }
                engine.startPlayback()
            }
        }
    }

    /// Attach and connect everything exactly once, before the engine ever
    /// runs. The graph is never touched again — buffers change, wiring never.
    private func ensureGraph() {
        guard !graphBuilt else { return }
        graphBuilt = true
        let format = AVAudioFormat(
            standardFormatWithSampleRate: SFXGenerator.sampleRate, channels: 2)
        engine.attach(bedPlayer)
        engine.connect(bedPlayer, to: engine.mainMixerNode, format: format)
        for player in sfxPool {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }
        engine.mainMixerNode.outputVolume = 0.85
    }

    // MARK: - Bed loop chain

    /// (Re)starts the engine and the boundary-swap chain: render bar 0, queue
    /// it twice so the player always holds one full bar beyond the one it is
    /// playing, then let each boundary callback append the next bar.
    private func startPlayback() {
        guard let world, anyAudio else { return }
        ensureGraph()
        AudioSessionSetup.shared.activate()
        engine.prepare()
        do { try engine.start() } catch { return }

        chainID += 1
        renderGen += 1
        renderInFlight = false
        pendingBed = nil
        currentBed = nil
        bedStep = 0
        bedPlayer.stop()
        bedPlayer.volume = bedVolume

        let id = chainID
        let gen = renderGen
        let recipe = BedRecipe(world: world, energy: energy, step: 0)
        Task { [weak self] in
            let buffer = await Self.renderBed(recipe)
            guard let self, self.chainID == id, self.renderGen == gen,
                self.engine.isRunning
            else { return }
            self.currentBed = buffer
            self.scheduleBedIteration(buffer, id: id)
            self.scheduleBedIteration(buffer, id: id)
            self.bedPlayer.play()
            self.bedStep = 1
            self.requestBedRender(step: 1)
        }
    }

    private func stopPlayback() {
        chainID += 1
        renderGen += 1
        renderInFlight = false
        pendingBed = nil
        currentBed = nil
        bedPlayer.stop()
        for player in sfxPool { player.stop() }
        engine.stop()
    }

    /// Queues one bar on the bed player. `.dataConsumed` fires as the render
    /// thread drains the bar — with a second bar always queued behind it,
    /// appending the next one from the main actor stays comfortably gapless.
    private func scheduleBedIteration(_ buffer: AVAudioPCMBuffer, id: Int) {
        bedPlayer.scheduleBuffer(
            buffer, at: nil, options: [], completionCallbackType: .dataConsumed
        ) { _ in
            Task { @MainActor in
                MusicEngine.shared.bedBoundary(id: id)
            }
        }
    }

    /// A loop boundary: append the freshest bar we have (the pending render if
    /// it landed, else repeat the current bar), then start rendering the next
    /// variation. This is the only place bed audio ever changes — swaps happen
    /// on bar lines, never mid-play.
    func bedBoundary(id: Int) {
        guard id == chainID, engine.isRunning else { return }
        guard let next = pendingBed ?? currentBed else { return }
        pendingBed = nil
        currentBed = next
        scheduleBedIteration(next, id: id)
        if !renderInFlight {
            bedStep += 1
            requestBedRender(step: bedStep)
        }
    }

    /// Renders the bar for `step` off the main thread and parks it in
    /// `pendingBed` for the next boundary. Reads the recipe at request time,
    /// so world changes and streak energy shape the very next bar.
    private func requestBedRender(step: Int) {
        guard let world else { return }
        renderGen += 1
        let gen = renderGen
        let id = chainID
        renderInFlight = true
        let recipe = BedRecipe(world: world, energy: energy, step: step)
        Task { [weak self] in
            let buffer = await Self.renderBed(recipe)
            guard let self, self.renderGen == gen, self.chainID == id
            else { return }
            self.renderInFlight = false
            self.pendingBed = buffer
        }
    }

    /// Everything SFXGenerator needs for one bar, detached from the World
    /// struct so the render hop carries only plain sendable values.
    private struct BedRecipe: Sendable {
        let root: Int
        let scale: World.Scale
        let voice: World.Voice
        let tempo: Double
        let energy: Double
        let step: Int

        init(world: World, energy: Double, step: Int) {
            root = world.musicRoot
            scale = world.musicScale
            voice = world.melodyVoice
            tempo = world.tempo
            self.energy = energy
            self.step = step
        }
    }

    /// Runs on the global executor (nonisolated async), keeping bar synthesis
    /// off the main thread; the fresh buffer transfers back via `sending`.
    private nonisolated static func renderBed(
        _ recipe: BedRecipe
    ) async -> sending AVAudioPCMBuffer {
        SFXGenerator.ambientBed(
            root: recipe.root, scale: recipe.scale, voice: recipe.voice,
            tempo: recipe.tempo, energy: recipe.energy, step: recipe.step)
    }

    var bedVolume: Float { isEnabled ? Float(0.7 + 0.3 * energy) : 0 }

    // MARK: - EventBus observation

    /// `EventBus.posted` is a single overwriting slot, and gameplay posts
    /// back-to-back within one main-actor turn (`wordFound` then
    /// `streakChanged`), so a plain observe-then-hop loop would drop the
    /// resolve chord on every streak word. Instead we harvest on both edges:
    /// `onChange` fires synchronously on the main actor during `willSet`,
    /// where the slot still holds the *previous* post — handle it if unseen,
    /// re-arm, and let a queued drain pick up the final committed post.
    /// Sequence numbers make every path idempotent.
    private var lastSeq = 0
    private var armedTokens = 0
    private var drainScheduled = false
    private var edgeDepth = 0

    private func armBusIfNeeded() {
        if armedTokens == 0 { armBusObservation() }
    }

    private func armBusObservation() {
        armedTokens += 1
        withObservationTracking {
            _ = EventBus.shared.posted
        } onChange: { [weak self] in
            guard let self else { return }
            // Posts only ever happen on the main actor (EventBus is
            // @MainActor), so the willSet that fires this runs there too.
            MainActor.assumeIsolated { self.busEdge() }
        }
    }

    private func busEdge() {
        armedTokens = max(0, armedTokens - 1)
        edgeDepth += 1
        defer { edgeDepth -= 1 }
        guard edgeDepth == 1 else { return }
        consumeBusIfNew()
        if armedTokens == 0 { armBusObservation() }
        scheduleDrain()
    }

    private func scheduleDrain() {
        guard !drainScheduled else { return }
        drainScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.drainScheduled = false
            self.consumeBusIfNew()
            if self.armedTokens == 0 { self.armBusObservation() }
        }
    }

    private func consumeBusIfNew() {
        guard let posted = EventBus.shared.posted, posted.seq > lastSeq
        else { return }
        lastSeq = posted.seq
        handle(posted.event)
    }

    // MARK: - Musical responses

    private func handle(_ event: WordEvent) {
        guard let world, sfxEnabled, engine.isRunning else { return }
        switch event {
        case .selectionChanged(let length):
            playSelection(length: length, world: world)

        case .wordFound(_, let points, let resonance):
            playResolve(points: points, resonance: resonance, world: world)

        case .wordRejected:
            // A miss softens the room a little.
            energy = max(0, energy - 0.25)
            bedPlayer.volume = bedVolume
            play(.thud, volume: 0.85) { SFXGenerator.rejectionThud() }

        case .streakChanged(let streak):
            energy = min(1, Double(streak) / 8)
            bedPlayer.volume = bedVolume

        case .puzzleComplete(let score):
            energy = 0
            bedPlayer.volume = bedVolume
            let run = 5 + min(3, score / 350)
            let root = world.musicRoot
            let scale = world.musicScale
            let voice = world.melodyVoice
            play(
                .flourish(root: root, scale: scale, voice: voice, run: run),
                volume: 1
            ) {
                SFXGenerator.completionFlourish(
                    rootMidi: root, scale: scale, voice: voice, runLength: run)
            }
        }
    }

    /// Each tile added to the selection walks one degree further up the
    /// world's scale, an octave above the bed — swipe length becomes melodic
    /// contour, and streak energy leans into the velocity.
    private func playSelection(length: Int, world: World) {
        guard length > 0 else { return }
        let degree = min(length - 1, 14)
        let midi = world.musicScale.midi(degree: degree, root: world.musicRoot + 12)
        let voice = world.melodyVoice
        let volume = Float(0.5 + 0.22 * energy + 0.02 * Double(min(length, 8)))
        play(.note(midi: midi, voice: voice), volume: volume) {
            SFXGenerator.note(midi: midi, voice: voice)
        }
    }

    /// A found word resolves as a chord whose voicing thickens with its point
    /// value (1 → cozy triad … 11 → seven-voice spread over a bass root); any
    /// resonance adds a voice, and rare resonance layers the world's shimmer.
    private func playResolve(
        points: Int, resonance: WordEvent.ResonanceTierEvent?, world: World
    ) {
        let base = switch points {
        case ..<2: 3
        case 2: 4
        case 3: 5
        case 4...6: 6
        default: 7
        }
        let richness = resonance != nil ? min(7, base + 1) : base
        let root = world.musicRoot
        let scale = world.musicScale
        let voice = world.melodyVoice
        play(
            .chord(root: root, scale: scale, richness: richness, voice: voice),
            volume: 0.95
        ) {
            SFXGenerator.resolveChord(
                rootMidi: root, scale: scale, richness: richness, voice: voice)
        }
        if resonance == .rare {
            play(.shimmer(root: root, scale: scale), volume: 0.85) {
                SFXGenerator.rareShimmer(rootMidi: root, scale: scale)
            }
        }
    }

    // MARK: - One-shot playback

    private enum SFXKey: Hashable {
        case note(midi: Int, voice: World.Voice)
        case chord(root: Int, scale: World.Scale, richness: Int, voice: World.Voice)
        case shimmer(root: Int, scale: World.Scale)
        case thud
        case flourish(root: Int, scale: World.Scale, voice: World.Voice, run: Int)
    }

    /// Plays a cached buffer immediately, or synthesizes it off the main
    /// thread first (a few milliseconds, once per distinct sound per world)
    /// and both caches and plays it on return.
    private func play(
        _ key: SFXKey, volume: Float,
        make: @escaping @Sendable () -> sending AVAudioPCMBuffer
    ) {
        if let cached = sfxCache[key] {
            playBuffer(cached, volume: volume)
            return
        }
        let id = chainID
        Task { [weak self] in
            let buffer = await Self.renderSFX(make)
            guard let self, self.anyAudio else { return }
            if self.sfxCache.count > 96 { self.sfxCache.removeAll() }
            self.sfxCache[key] = buffer
            guard self.chainID == id, self.engine.isRunning else { return }
            self.playBuffer(buffer, volume: volume)
        }
    }

    private nonisolated static func renderSFX(
        _ make: @Sendable () -> sending AVAudioPCMBuffer
    ) async -> sending AVAudioPCMBuffer {
        make()
    }

    /// Round-robin voice stealing across the pool: the oldest player is
    /// stopped and reused, so rapid selection runs never queue behind each
    /// other and polyphony stays bounded.
    private func playBuffer(_ buffer: AVAudioPCMBuffer, volume: Float) {
        guard engine.isRunning else { return }
        let player = sfxPool[sfxCursor]
        sfxCursor = (sfxCursor + 1) % sfxPool.count
        player.stop()
        player.volume = volume
        player.scheduleBuffer(buffer, at: nil)
        player.play()
    }
}
