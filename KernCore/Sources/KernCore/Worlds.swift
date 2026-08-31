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
    case winter, spring, easter, summer, fourthofjuly

    public var isSeasonal: Bool { self == .easter || Self.seasons[self] != nil }

    /// Inclusive (month, day) windows in the player's calendar. Overlaps are
    /// deliberate — October evenings offer both Autumn and Halloween — and
    /// together the windows cover every day of the year with at least one
    /// season to enjoy. Easter is movable and computed, not tabled.
    static let seasons: [WorldID: (from: (Int, Int), through: (Int, Int))] = [
        .winter: ((1, 8), (3, 19)),
        .spring: ((3, 20), (6, 20)),
        .summer: ((6, 21), (9, 21)),
        .fourthofjuly: ((6, 28), (7, 5)),
        .autumn: ((9, 22), (11, 30)),
        .halloween: ((10, 15), (11, 1)),
        .harvest: ((11, 15), (11, 30)),
        .snowfall: ((12, 1), (12, 26)),
        .midnight: ((12, 27), (1, 7)),  // wraps the year boundary
    ]

    public func isAvailable(on day: Date, calendar: Calendar = .current) -> Bool {
        if self == .easter { return Self.isEasterSeason(day, calendar: calendar) }
        guard let window = Self.seasons[self] else { return true }
        let c = calendar.dateComponents([.month, .day], from: day)
        let now = (c.month! * 100) + c.day!
        let from = window.from.0 * 100 + window.from.1
        let through = window.through.0 * 100 + window.through.1
        return from <= through
            ? (now >= from && now <= through)
            : (now >= from || now <= through)  // wrapping window
    }

    /// Two weeks before Easter Sunday through the week after — computed with
    /// the anonymous Gregorian computus, so it stays pure date math (same
    /// answer on every device, offline, forever).
    static func isEasterSeason(_ day: Date, calendar: Calendar) -> Bool {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        guard let year = c.year else { return false }
        let (month, dayOfMonth) = Self.easterSunday(year: year)
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = dayOfMonth
        guard
            let easter = calendar.date(from: comps),
            let start = calendar.date(byAdding: .day, value: -14, to: easter),
            let end = calendar.date(byAdding: .day, value: 7, to: easter),
            let today = calendar.date(from: DateComponents(year: c.year, month: c.month, day: c.day))
        else { return false }
        return today >= calendar.startOfDay(for: start) && today <= calendar.startOfDay(for: end)
    }

    /// Anonymous Gregorian computus (Meeus). Easter 2026 = April 5.
    public static func easterSunday(year: Int) -> (month: Int, day: Int) {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        return ((h + l - 7 * m + 114) / 31, ((h + l - 7 * m + 114) % 31) + 1)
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
