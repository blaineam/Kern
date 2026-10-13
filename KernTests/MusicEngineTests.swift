import AVFAudio
import Foundation
import Testing
import UIKit
@testable import Kern

/// Drives the real `MusicEngine` singleton (and the `AudioSessionSetup`
/// observers wired to it) with no wall-clock waits: bar renders are awaited by
/// polling the engine's own state, loop boundaries are fired by hand, and
/// notifications are posted directly. Serialized because the engine is
/// process-wide state.
@Suite(.serialized) @MainActor struct MusicEngineTests {
    private let engine = MusicEngine.shared

    /// Polls (yielding, never sleeping) until `condition` holds. The deadline
    /// only bounds a genuine hang; passing never depends on it.
    private func until(
        _ what: String, _ condition: () -> Bool,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async {
        let deadline = ContinuousClock.now + .seconds(60)
        while !condition() {
            if ContinuousClock.now > deadline {
                Issue.record("timed out waiting for \(what)", sourceLocation: sourceLocation)
                return
            }
            await Task.yield()
        }
    }

    /// Runs `body` with known dials and puts the player's dials back after.
    func withDials(
        music: Bool, sfx: Bool, _ body: () async -> Void
    ) async {
        let savedMusic = engine.isEnabled, savedSFX = engine.sfxEnabled
        engine.stop()
        engine.setEnabled(music)
        engine.setSFXEnabled(sfx)
        defer {
            engine.stop()
            engine.setEnabled(savedMusic)
            engine.setSFXEnabled(savedSFX)
            engine.stop()
        }
        await body()
    }

    private func runningBed(_ world: World = WorldCatalog.ocean) async {
        engine.start(world: world)
        await until("the first bar") { engine.currentBed != nil }
    }

    @Test func dialsPersistIndependently() async {
        await withDials(music: true, sfx: true) {
            engine.setEnabled(false)
            #expect(!engine.isEnabled && engine.sfxEnabled)
            #expect(UserDefaults.standard.bool(forKey: "kern.music.enabled") == false)
            #expect(UserDefaults.standard.bool(forKey: "kern.sfx.enabled") == true)
            engine.setSFXEnabled(false)
            #expect(UserDefaults.standard.bool(forKey: "kern.sfx.enabled") == false)
            engine.setEnabled(true)
            #expect(engine.isEnabled && !engine.sfxEnabled)
            #expect(UserDefaults.standard.bool(forKey: "kern.music.enabled") == true)
        }
    }

    @Test func bothDialsOffKeepTheEngineDown() async {
        await withDials(music: false, sfx: false) {
            engine.start(world: WorldCatalog.ocean)
            #expect(!engine.isEngineRunning, "no dial on means no engine")
            #expect(engine.currentBed == nil)
            // Turning a dial on later resumes the remembered world in place.
            engine.setSFXEnabled(true)
            #expect(engine.isEngineRunning)
            engine.setSFXEnabled(false)
            #expect(!engine.isEngineRunning, "the last dial off stops everything")
            engine.setEnabled(true)
            #expect(engine.isEngineRunning)
            engine.setEnabled(false)
            #expect(!engine.isEngineRunning)
        }
    }

    @Test func theBedIsMutedButTheEngineRunsWhenOnlySFXIsOn() async {
        await withDials(music: false, sfx: true) {
            await runningBed()
            #expect(engine.isEngineRunning)
            #expect(engine.bedVolume == 0, "music off mutes the bed")
            engine.setEnabled(true)
            #expect(engine.bedVolume > 0.69)
        }
    }

    @Test func theEngineRunsForMusicAloneAndIgnoresGameplayEvents() async {
        await withDials(music: true, sfx: false) {
            await runningBed()
            #expect(engine.isEngineRunning)
            let before = engine.energy
            EventBus.shared.post(.streakChanged(8))
            for _ in 0..<50 { await Task.yield() }
            #expect(engine.energy == before, "with sound effects off the bus is not answered")
        }
    }

    @Test func barBoundariesSwapInThePendingBarAndRenderTheNext() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            #expect(engine.bedStep >= 1)
            await until("the next bar") { engine.pendingBed != nil }
            let pending = engine.pendingBed
            let step = engine.bedStep
            engine.bedBoundary(id: engine.chainID)
            #expect(engine.currentBed === pending, "the freshly rendered bar takes over at the line")
            #expect(engine.pendingBed == nil)
            #expect(engine.bedStep == step + 1, "and the following variation is requested")

            // With nothing pending the current bar simply repeats.
            let current = engine.currentBed
            engine.bedBoundary(id: engine.chainID)
            #expect(engine.currentBed === current)
            #expect(engine.bedStep == step + 1, "a render is already in flight")
        }
    }

    @Test func staleBoundariesFromAnOldChainAreIgnored() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            await until("the next bar") { engine.pendingBed != nil }
            let pending = engine.pendingBed
            engine.bedBoundary(id: engine.chainID - 1)
            #expect(engine.pendingBed === pending, "a stale callback must not consume anything")
        }
    }

    @Test func gameplayEventsMoveTheStreakEnergyAndTheBedVolume() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            EventBus.shared.post(.streakChanged(8))
            await until("full energy") { engine.energy == 1 }
            #expect(abs(engine.bedVolume - 1.0) < 1e-6)

            EventBus.shared.post(.streakChanged(4))
            await until("half energy") { engine.energy == 0.5 }
            #expect(abs(engine.bedVolume - 0.85) < 1e-6)

            EventBus.shared.post(.wordRejected)
            await until("a softened room") { engine.energy == 0.25 }

            EventBus.shared.post(.streakChanged(8))
            await until("full energy again") { engine.energy == 1 }
            EventBus.shared.post(.puzzleComplete(score: 5_000))
            await until("a spent room") { engine.energy == 0 }
            #expect(abs(engine.bedVolume - 0.7) < 1e-6)
        }
    }

    @Test func everyKindOfEventIsAnsweredWithoutDisturbingTheEngine() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            let chain = engine.chainID
            let events: [WordEvent] = [
                .selectionChanged(length: 0), .selectionChanged(length: 3),
                .selectionChanged(length: 40),
                .wordFound(word: "tide", points: 1, resonance: nil),
                .wordFound(word: "reef", points: 2, resonance: .common),
                .wordFound(word: "kraken", points: 3, resonance: .rare),
                .wordFound(word: "leviathan", points: 5, resonance: .common),
                .wordFound(word: "abyssopelagic", points: 11, resonance: nil),
            ]
            for event in events {
                EventBus.shared.post(event)
                for _ in 0..<20 { await Task.yield() }
            }
            // Re-posting the same sounds takes the cached-buffer path.
            for event in events {
                EventBus.shared.post(event)
                for _ in 0..<20 { await Task.yield() }
            }
            #expect(engine.isEngineRunning)
            #expect(engine.chainID == chain, "one-shots never restart the bed chain")
        }
    }

    @Test func aNewWorldGreetsYouCalmlyOnABarLine() async {
        await withDials(music: true, sfx: true) {
            await runningBed(WorldCatalog.ocean)
            EventBus.shared.post(.streakChanged(8))
            await until("full energy") { engine.energy == 1 }
            let chain = engine.chainID

            engine.start(world: WorldCatalog.forest)
            #expect(engine.energy == 0.3, "a fresh world greets you calmly")
            #expect(engine.bedStep == 0)
            #expect(engine.pendingBed == nil)
            #expect(engine.chainID == chain, "handover rides the running chain, no teardown")

            // Re-targeting the same world is a no-op.
            engine.start(world: WorldCatalog.forest)
            #expect(engine.energy == 0.3)
        }
    }

    @Test func lifecyclePauseHoldsTheEngineAndResumeRestartsIt() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            engine.pauseForLifecycle()
            #expect(!engine.isEngineRunning)
            engine.pauseForLifecycle()  // already held: harmless
            engine.resumeFromLifecycle()
            #expect(engine.isEngineRunning)
            engine.resumeFromLifecycle()  // already running: harmless
            #expect(engine.isEngineRunning)
        }
    }

    @Test func stoppingForgetsTheWorldSoLifecycleResumeStaysQuiet() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            engine.stop()
            #expect(!engine.isEngineRunning)
            engine.resumeFromLifecycle()
            #expect(!engine.isEngineRunning, "no world, nothing to resume")
        }
    }

    @Test func aRouteChangeThatStopsTheEngineRebuildsTheChain() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            let chain = engine.chainID
            NotificationCenter.default.post(
                name: .AVAudioEngineConfigurationChange, object: engine.engine)
            await until("a rebuilt chain") { engine.chainID > chain }
            #expect(engine.isEngineRunning)
        }
    }

    @Test func configurationChangesAreIgnoredWithoutAWorld() async {
        await withDials(music: true, sfx: true) {
            engine.stop()
            let chain = engine.chainID
            NotificationCenter.default.post(
                name: .AVAudioEngineConfigurationChange, object: engine.engine)
            for _ in 0..<50 { await Task.yield() }
            #expect(engine.chainID == chain)
            #expect(!engine.isEngineRunning)
        }
    }

    // MARK: AudioSessionSetup

    @Test func sessionIsAmbientAndActivationIsIdempotent() async {
        AudioSessionSetup.shared.activate()
        AudioSessionSetup.shared.activate()
        #expect(AVAudioSession.sharedInstance().category == .ambient)
    }

    @Test func resigningActiveHoldsTheEngineAndBecomingActiveResumesIt() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            NotificationCenter.default.post(
                name: UIApplication.willResignActiveNotification, object: nil)
            await until("a held engine") { !engine.isEngineRunning }
            NotificationCenter.default.post(
                name: UIApplication.didBecomeActiveNotification, object: nil)
            await until("a resumed engine") { engine.isEngineRunning }
        }
    }

    @Test func onlyTheEndOfAnInterruptionResumesTheMusic() async {
        await withDials(music: true, sfx: true) {
            await runningBed()
            func interruption(_ type: AVAudioSession.InterruptionType) {
                NotificationCenter.default.post(
                    name: AVAudioSession.interruptionNotification, object: nil,
                    userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue])
            }
            engine.pauseForLifecycle()
            interruption(.began)
            for _ in 0..<50 { await Task.yield() }
            #expect(!engine.isEngineRunning, "a call starting must not restart the bed")
            interruption(.ended)
            await until("a resumed engine") { engine.isEngineRunning }

            // A malformed payload is ignored rather than crashing.
            engine.pauseForLifecycle()
            NotificationCenter.default.post(
                name: AVAudioSession.interruptionNotification, object: nil)
            for _ in 0..<50 { await Task.yield() }
            #expect(!engine.isEngineRunning)
        }
    }
}
