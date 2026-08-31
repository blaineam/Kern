import CryptoKit
import Foundation

/// The environments. Visuals and music live app-side (a `World` spec per id);
/// the engine owns identity, availability, rotation, and resonance content.
/// Eight evergreen worlds plus five seasonal ones that appear automatically
/// on the calendar — availability derives from the date alone, so the daily
/// rotation stays identical for everyone, offline.
public enum WorldID: String, CaseIterable, Sendable, Codable {
    case ocean, sunset, forest, desert, library, park, river, printshop
    case autumn, halloween, harvest, snowfall, midnight

    public var isSeasonal: Bool { Self.seasons[self] != nil }

    /// Inclusive (month, day) windows in the player's calendar. Overlaps are
    /// deliberate — October evenings offer both Autumn and Halloween.
    static let seasons: [WorldID: (from: (Int, Int), through: (Int, Int))] = [
        .autumn: ((9, 22), (11, 30)),
        .halloween: ((10, 15), (11, 1)),
        .harvest: ((11, 15), (11, 30)),
        .snowfall: ((12, 1), (12, 26)),
        .midnight: ((12, 27), (1, 7)),  // wraps the year boundary
    ]

    public func isAvailable(on day: Date, calendar: Calendar = .current) -> Bool {
        guard let window = Self.seasons[self] else { return true }
        let c = calendar.dateComponents([.month, .day], from: day)
        let now = (c.month! * 100) + c.day!
        let from = window.from.0 * 100 + window.from.1
        let through = window.through.0 * 100 + window.through.1
        return from <= through
            ? (now >= from && now <= through)
            : (now >= from || now <= through)  // wrapping window
    }

    public static func available(on day: Date, calendar: Calendar = .current) -> [WorldID] {
        allCases.filter { $0.isAvailable(on: day, calendar: calendar) }
    }

    /// World-of-the-day rotation — seeded like puzzles, over the worlds
    /// available on that date, so seasonal worlds join the dailies on their
    /// own dates everywhere at once.
    public static func ofDay(_ day: Date, calendar: Calendar = .current) -> WorldID {
        let pool = available(on: day, calendar: calendar)
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        let key = String(format: "kern.world.%04d-%02d-%02d", c.year!, c.month!, c.day!)
        let digest = SHA256.hash(data: Data(key.utf8))
        let value = digest.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self).bigEndian }
        return pool[Int(value % UInt64(pool.count))]
    }
}

/// A world's resonance vocabulary: the words it reacts to, in two tiers.
/// Every entry is guaranteed playable (validated against the DAWG both by
/// Tools/validate_resonance.py at authoring time and by the test suite).
public struct Resonance: Sendable {
    public enum Tier: Sendable { case common, rare }

    public let common: Set<String>
    public let rare: Set<String>

    public var allWords: Set<String> { common.union(rare) }

    public func tier(of word: String) -> Tier? {
        if rare.contains(word) { return .rare }
        if common.contains(word) { return .common }
        return nil
    }

    public static func load(_ world: WorldID) -> Resonance {
        load(world, bundle: .module)
    }

    static func load(_ world: WorldID, bundle: Bundle) -> Resonance {
        guard
            let url = bundle.url(
                forResource: world.rawValue, withExtension: "resonance.txt", subdirectory: "Worlds"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            // Shipping resource; absence is a build defect surfaced by tests.
            return Resonance(common: [], rare: [])
        }
        var common = Set<String>()
        var rare = Set<String>()
        for line in text.split(separator: "\n") {
            let s = line.trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty, !s.hasPrefix("#") else { continue }
            if s.hasPrefix("*") {
                rare.insert(String(s.dropFirst()).lowercased())
            } else {
                common.insert(s.lowercased())
            }
        }
        return Resonance(common: common, rare: rare)
    }
}
