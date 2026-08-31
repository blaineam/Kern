import CryptoKit
import Foundation

/// Deterministic randomness. The whole fairness model rests on this: the same seed
/// produces the same puzzle on every device with no server involved.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

public enum DailySeed {
    /// Everyone in the world derives the same seed for a given mode + calendar day,
    /// entirely offline: SHA-256("kern.<mode>.<yyyy-MM-dd>") → first 8 bytes.
    /// The day boundary is the PLAYER'S calendar day (local time zone), matching
    /// how people think about "today's puzzle".
    public static func seed(mode: GameMode, day: Date, calendar: Calendar = .current) -> UInt64 {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        let key = String(format: "kern.%@.%04d-%02d-%02d", mode.rawValue, c.year!, c.month!, c.day!)
        let digest = SHA256.hash(data: Data(key.utf8))
        return digest.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self).bigEndian }
    }
}

public enum GameMode: String, CaseIterable, Sendable, Codable {
    case wheel, search, chain
}
