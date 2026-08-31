import KernCore
import SwiftUI

/// Everything expressive in Kern rides this bus: gameplay posts, the world
/// scene and the music engine listen. One direction only — listeners may
/// never influence play (the fairness rule, structurally).
enum WordEvent: Equatable, Sendable {
    /// Live selection length while dragging (0 = cleared). Drives melodic
    /// contour and tile shimmer.
    case selectionChanged(length: Int)
    case wordFound(word: String, points: Int, resonance: ResonanceTierEvent?)
    case wordRejected
    case streakChanged(Int)
    case puzzleComplete(score: Int)

    enum ResonanceTierEvent: Equatable, Sendable { case common, rare }
}

@MainActor
@Observable
final class EventBus {
    static let shared = EventBus()

    struct Posted: Equatable {
        let seq: Int
        let event: WordEvent
    }

    private(set) var posted: Posted?

    func post(_ event: WordEvent) {
        posted = Posted(seq: (posted?.seq ?? 0) + 1, event: event)
    }
}
