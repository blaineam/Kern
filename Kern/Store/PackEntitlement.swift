import Foundation

/// The one small seam between "what a player owns" and "what the app unlocks".
///
/// Every game in the portfolio gates its optional extras through a type that
/// answers `isActive`. Besides the game's own one-time packs, the Player Won
/// subscription (the shared `MillerSuite` package) plugs in as a second
/// ``PackEntitlementSource``: any active source unlocks everything, with no
/// change to the gating code or the UI.
protocol PackEntitlementSource: Sendable {
    /// Cheap, offline-safe answer; may be a cached value.
    var isActive: Bool { get }
}

/// A source that is never active.
struct NoBundleEntitlement: PackEntitlementSource {
    var isActive: Bool { false }
}
