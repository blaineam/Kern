import Foundation

/// The clock the score is measured against — and it only runs while the player
/// is actually playing.
///
/// Elapsed time is the speed half of `Scoring.score`, so every second this
/// type counts costs the player points. It used to be a single `started`
/// date subtracted from `Date.now`, which meant a phone call, a notification,
/// a locked screen, a trip to the home screen, or an app the player switched
/// to for ten minutes all spent the same clock as thinking about the board.
/// That is not play, and charging for it was a scoring bug, not a rule.
///
/// So the clock is kept as two pieces instead of one instant: `played`, the
/// segments already banked, plus the segment currently running. Pausing folds
/// the running segment into `played` and stops; resuming opens a new one.
/// `elapsed` is their sum and is the ONE number anything may score, display,
/// or persist.
///
/// **Fairness.** Pausing can only ever *remove* seconds from a running total —
/// it never subtracts from what was already banked and it never runs backwards
/// — so a paused run is scored exactly like a continuous run of the same
/// playing time, and no amount of pausing can reach a score continuous play
/// could not. The other half of that promise is the UI's: the board is hidden
/// while the clock is stopped, so a pause buys thinking time about nothing.
public struct PlayClock: Equatable, Sendable {
    /// Why the clock is stopped. More than one can hold at once, which is the
    /// whole reason this is a set: a player who pauses by hand and then
    /// switches apps must still be paused when they come back.
    public struct Reasons: OptionSet, Sendable, Equatable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        /// The player tapped Pause. Only tapping Resume clears it.
        public static let player = Reasons(rawValue: 1 << 0)
        /// The board is not in front of the player: the app left `.active`, or
        /// the play screen was navigated away from.
        public static let away = Reasons(rawValue: 1 << 1)
    }

    /// Seconds banked from finished play segments.
    public private(set) var played: TimeInterval
    /// When the segment now running began, or nil while paused or stopped.
    public private(set) var runningSince: Date?
    public private(set) var reasons: Reasons
    /// A finished puzzle's clock: folded, and never allowed to run again. The
    /// completion card is still on screen while the app can go inactive and
    /// come back, and that must not restart a solved board's timer.
    public private(set) var isStopped: Bool

    /// A clock that starts running immediately — a player handed a board is
    /// playing.
    public init(startedAt now: Date) {
        self.played = 0
        self.runningSince = now
        self.reasons = []
        self.isStopped = false
    }

    /// Rehydrate banked time: a restored session resumes the clock where it
    /// stopped rather than restarting it or double-counting the time away.
    public init(played: TimeInterval, startedAt now: Date?) {
        self.played = max(0, played)
        self.runningSince = now
        self.reasons = []
        self.isStopped = false
    }

    public var isRunning: Bool { runningSince != nil }
    public var isPaused: Bool { !reasons.isEmpty }

    /// Playing time so far. Pass the instant you are measuring at; production
    /// passes `.now`, tests pass whatever they like.
    public func elapsed(at now: Date) -> TimeInterval {
        guard let runningSince else { return played }
        // Clamped: a backwards jump in the device clock (an NTP correction,
        // a timezone-fiddling player) freezes this segment rather than
        // refunding time already played.
        return played + max(0, now.timeIntervalSince(runningSince))
    }

    /// Stop for `reason`, banking whatever the running segment is worth.
    /// Idempotent: pausing twice for the same reason costs nothing.
    public mutating func pause(for reason: Reasons, at now: Date) {
        reasons.insert(reason)
        fold(at: now)
    }

    /// Clear `reason`; the clock restarts only once nothing is holding it.
    /// A stopped (finished) clock never restarts.
    public mutating func resume(from reason: Reasons, at now: Date) {
        reasons.remove(reason)
        guard reasons.isEmpty, !isStopped, runningSince == nil else { return }
        runningSince = now
    }

    /// The final reading. Banks the last segment and freezes it for good.
    public mutating func stop(at now: Date) {
        fold(at: now)
        isStopped = true
    }

    private mutating func fold(at now: Date) {
        played = elapsed(at: now)
        runningSince = nil
    }
}
