import AVFAudio
import UIKit

/// Session policy and app-lifecycle glue for the music engine — the one Audio
/// file allowed to import UIKit.
///
/// Kern is `.ambient`: it honors the silent switch and mixes politely with
/// whatever the player already has on. The engine calls `activate()` when it
/// starts; from then on this object pauses the bed when the app resigns
/// active and resumes it on return (or when an audio interruption ends).
@MainActor
final class AudioSessionSetup {
    static let shared = AudioSessionSetup()

    private var configured = false

    private init() {}

    /// Idempotent: configures the category and installs lifecycle observers
    /// on first call, then simply (re)activates the session.
    func activate() {
        let session = AVAudioSession.sharedInstance()
        if !configured {
            configured = true
            try? session.setCategory(.ambient, mode: .default)
            installObservers()
        }
        try? session.setActive(true)
    }

    private func installObservers() {
        let center = NotificationCenter.default
        // UIApplication notifications post on the main thread, but the block
        // observer's closure is nonisolated — hop explicitly and touch the
        // engine only from the main actor.
        center.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil,
            queue: nil
        ) { _ in
            Task { @MainActor in
                MusicEngine.shared.pauseForLifecycle()
            }
        }
        center.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil,
            queue: nil
        ) { _ in
            Task { @MainActor in
                MusicEngine.shared.resumeFromLifecycle()
            }
        }
        // Interruptions (calls, Siri, other apps taking the stage) post on an
        // arbitrary thread; extract the sendable payload before hopping.
        center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil,
            queue: nil
        ) { note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor in
                guard type == AVAudioSession.InterruptionType.ended.rawValue
                else { return }
                MusicEngine.shared.resumeFromLifecycle()
            }
        }
    }
}
