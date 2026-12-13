import KernCore
import SwiftUI

/// App-side spec for one environment: everything a world looks and sounds
/// like. Identity and resonance content live in KernCore; this is presentation.
/// A world commits to one look (its whole point is atmosphere), so palettes
/// are absolute rather than light/dark adaptive.
struct World: Identifiable, Sendable {
    enum Scale: Sendable {
        case majorPentatonic, minorPentatonic, dorian, lydian, hijaz
    }

    enum Voice: Sendable {
        case pad, pluck, felt, mechanical
    }

    let id: WorldID
    let displayName: String

    let backgroundTop: Color
    let backgroundMid: Color
    let backgroundBottom: Color
    let tileFace: Color
    let tileInk: Color
    let accent: Color

    /// MIDI root note for the generative music engine (60 = middle C).
    let musicRoot: Int
    let musicScale: Scale
    let tempo: Double
    let melodyVoice: Voice

    var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [backgroundTop, backgroundMid, backgroundBottom],
            startPoint: .top, endPoint: .bottom)
    }
}

enum WorldCatalog {
    static let ocean = World(
        id: .ocean, displayName: String(localized: "Ocean"),
        backgroundTop: Color(hex: 0x052A3E), backgroundMid: Color(hex: 0x0A4A63),
        backgroundBottom: Color(hex: 0x0E6B7E),
        tileFace: Color(hex: 0xF2F7F5), tileInk: Color(hex: 0x143642),
        accent: Color(hex: 0x35C4B5),
        musicRoot: 50, musicScale: .minorPentatonic, tempo: 66, melodyVoice: .pad)

    static let sunset = World(
        id: .sunset, displayName: String(localized: "Sunset"),
        backgroundTop: Color(hex: 0x2B1B44), backgroundMid: Color(hex: 0x7A2E52),
        backgroundBottom: Color(hex: 0xD96C3F),
        tileFace: Color(hex: 0xFFF3E4), tileInk: Color(hex: 0x4A2338),
        accent: Color(hex: 0xFF9E5E),
        musicRoot: 57, musicScale: .lydian, tempo: 72, melodyVoice: .felt)

    static let forest = World(
        id: .forest, displayName: String(localized: "Forest"),
        backgroundTop: Color(hex: 0x12261E), backgroundMid: Color(hex: 0x1E4032),
        backgroundBottom: Color(hex: 0x2E5C43),
        tileFace: Color(hex: 0xF1F5EC), tileInk: Color(hex: 0x1F3D2B),
        accent: Color(hex: 0x7FB069),
        musicRoot: 55, musicScale: .dorian, tempo: 76, melodyVoice: .pluck)

    static let desert = World(
        id: .desert, displayName: String(localized: "Desert"),
        backgroundTop: Color(hex: 0x3E2A1F), backgroundMid: Color(hex: 0x8A5A33),
        backgroundBottom: Color(hex: 0xC98A4B),
        tileFace: Color(hex: 0xFBF3E4), tileInk: Color(hex: 0x4C331F),
        accent: Color(hex: 0xE0A458),
        musicRoot: 52, musicScale: .hijaz, tempo: 70, melodyVoice: .pluck)

    static let library = World(
        id: .library, displayName: String(localized: "Library"),
        backgroundTop: Color(hex: 0x241D16), backgroundMid: Color(hex: 0x3E3226),
        backgroundBottom: Color(hex: 0x59452F),
        tileFace: Color(hex: 0xF5EDDE), tileInk: Color(hex: 0x33281A),
        accent: Color(hex: 0xB08D57),
        musicRoot: 48, musicScale: .majorPentatonic, tempo: 60, melodyVoice: .felt)

    static let park = World(
        id: .park, displayName: String(localized: "Park"),
        backgroundTop: Color(hex: 0x1C3A2A), backgroundMid: Color(hex: 0x3E7C4F),
        backgroundBottom: Color(hex: 0x7FB86B),
        tileFace: Color(hex: 0xF4FAEF), tileInk: Color(hex: 0x24422C),
        accent: Color(hex: 0xF2C14E),
        musicRoot: 62, musicScale: .majorPentatonic, tempo: 84, melodyVoice: .pluck)

    static let river = World(
        id: .river, displayName: String(localized: "River"),
        backgroundTop: Color(hex: 0x14303B), backgroundMid: Color(hex: 0x1F5F6B),
        backgroundBottom: Color(hex: 0x3E8989),
        tileFace: Color(hex: 0xEFF7F6), tileInk: Color(hex: 0x173D42),
        accent: Color(hex: 0x63C7B2),
        musicRoot: 57, musicScale: .majorPentatonic, tempo: 78, melodyVoice: .pad)

    static let printshop = World(
        id: .printshop, displayName: String(localized: "Print Shop"),
        backgroundTop: Color(hex: 0x16161A), backgroundMid: Color(hex: 0x232328),
        backgroundBottom: Color(hex: 0x2E2E35),
        tileFace: Color(hex: 0xF5F1E8), tileInk: Color(hex: 0x1C1C21),
        accent: Color(hex: 0xC8442A),
        musicRoot: 45, musicScale: .minorPentatonic, tempo: 88, melodyVoice: .mechanical)

    // Seasonal worlds — join the picker and daily rotation on their calendar
    // windows (KernCore owns the dates).
    static let autumn = World(
        id: .autumn, displayName: String(localized: "Autumn"),
        backgroundTop: Color(hex: 0x3A1F14), backgroundMid: Color(hex: 0x7A3B1E),
        backgroundBottom: Color(hex: 0xB5651D),
        tileFace: Color(hex: 0xFBF1E3), tileInk: Color(hex: 0x4A2B18),
        accent: Color(hex: 0xE8842C),
        musicRoot: 55, musicScale: .dorian, tempo: 72, melodyVoice: .felt)

    static let halloween = World(
        id: .halloween, displayName: String(localized: "Halloween"),
        backgroundTop: Color(hex: 0x14101E), backgroundMid: Color(hex: 0x2A1B3D),
        backgroundBottom: Color(hex: 0x43265E),
        tileFace: Color(hex: 0xF7E8D0), tileInk: Color(hex: 0x241430),
        accent: Color(hex: 0xF26D21),
        musicRoot: 47, musicScale: .minorPentatonic, tempo: 80, melodyVoice: .pluck)

    static let harvest = World(
        id: .harvest, displayName: String(localized: "Harvest"),
        backgroundTop: Color(hex: 0x33231A), backgroundMid: Color(hex: 0x6B4423),
        backgroundBottom: Color(hex: 0x96602C),
        tileFace: Color(hex: 0xFAF0DC), tileInk: Color(hex: 0x40301E),
        accent: Color(hex: 0xD9822B),
        musicRoot: 50, musicScale: .majorPentatonic, tempo: 66, melodyVoice: .felt)

    static let snowfall = World(
        id: .snowfall, displayName: String(localized: "Snowfall"),
        backgroundTop: Color(hex: 0x0E1B2E), backgroundMid: Color(hex: 0x1C3A5F),
        backgroundBottom: Color(hex: 0x2E5E8C),
        tileFace: Color(hex: 0xF7FAFF), tileInk: Color(hex: 0x1A2B44),
        accent: Color(hex: 0xD64545),
        musicRoot: 60, musicScale: .majorPentatonic, tempo: 63, melodyVoice: .pad)

    static let midnight = World(
        id: .midnight, displayName: String(localized: "Midnight"),
        backgroundTop: Color(hex: 0x08080F), backgroundMid: Color(hex: 0x141428),
        backgroundBottom: Color(hex: 0x232345),
        tileFace: Color(hex: 0xF2F0FA), tileInk: Color(hex: 0x16162B),
        accent: Color(hex: 0xE8C547),
        musicRoot: 57, musicScale: .lydian, tempo: 92, melodyVoice: .pluck)

    static let winter = World(
        id: .winter, displayName: String(localized: "Winter"),
        backgroundTop: Color(hex: 0x1B2735), backgroundMid: Color(hex: 0x2E4257),
        backgroundBottom: Color(hex: 0x46617A),
        tileFace: Color(hex: 0xF4F8FB), tileInk: Color(hex: 0x1C2B3A),
        accent: Color(hex: 0x7FC4E8),
        musicRoot: 62, musicScale: .majorPentatonic, tempo: 58, melodyVoice: .felt)

    static let spring = World(
        id: .spring, displayName: String(localized: "Spring"),
        backgroundTop: Color(hex: 0x2B4A3E), backgroundMid: Color(hex: 0x4E7D5B),
        backgroundBottom: Color(hex: 0x7FAF6F),
        tileFace: Color(hex: 0xF7FBF0), tileInk: Color(hex: 0x29472F),
        accent: Color(hex: 0xF6A7C1),
        musicRoot: 64, musicScale: .lydian, tempo: 80, melodyVoice: .pluck)

    static let easter = World(
        id: .easter, displayName: String(localized: "Easter"),
        backgroundTop: Color(hex: 0x4F3A6B), backgroundMid: Color(hex: 0x7B5E9E),
        backgroundBottom: Color(hex: 0xA98FCB),
        tileFace: Color(hex: 0xFDF7EC), tileInk: Color(hex: 0x43305C),
        accent: Color(hex: 0xF9C74F),
        musicRoot: 60, musicScale: .majorPentatonic, tempo: 76, melodyVoice: .felt)

    static let summer = World(
        id: .summer, displayName: String(localized: "Summer"),
        backgroundTop: Color(hex: 0x14424F), backgroundMid: Color(hex: 0x1F6E73),
        backgroundBottom: Color(hex: 0x37A08B),
        tileFace: Color(hex: 0xFFFBEA), tileInk: Color(hex: 0x123F45),
        accent: Color(hex: 0xFFC145),
        musicRoot: 59, musicScale: .majorPentatonic, tempo: 96, melodyVoice: .pluck)

    static let fourthOfJuly = World(
        id: .fourthofjuly, displayName: String(localized: "Fourth of July"),
        backgroundTop: Color(hex: 0x10182E), backgroundMid: Color(hex: 0x1B2A52),
        backgroundBottom: Color(hex: 0x2E3F73),
        tileFace: Color(hex: 0xF8F8FC), tileInk: Color(hex: 0x131C36),
        accent: Color(hex: 0xE63946),
        musicRoot: 57, musicScale: .majorPentatonic, tempo: 104, melodyVoice: .mechanical)

    static let all: [World] = [
        ocean, sunset, forest, desert, library, park, river, printshop,
        autumn, halloween, harvest, snowfall, midnight,
        winter, spring, easter, summer, fourthOfJuly,
    ]

    static func world(for id: WorldID) -> World {
        all.first { $0.id == id } ?? ocean
    }

    /// The worlds a player can pick right now — evergreens plus in-season.
    static func available(on day: Date = .now) -> [World] {
        WorldID.available(on: day).map(world(for:))
    }
}

/// The default experience: a shuffle-bag walk through every available world —
/// each one visits before any repeats, never the same world twice in a row.
@MainActor
@Observable
final class WorldShuffler {
    static let shared = WorldShuffler(allowed: { WorldPackStore.shared.isUnlocked($0) })

    private var bag: [WorldID] = []
    private(set) var current: WorldID = .ocean
    /// Which worlds the player may be shown (the packs they own). The shuffle
    /// never lands on a world they would have to buy.
    private let allowed: @MainActor (WorldID) -> Bool

    init(allowed: @escaping @MainActor (WorldID) -> Bool = { _ in true }) {
        self.allowed = allowed
        advance()
    }

    func advance() {
        if bag.isEmpty {
            var pool = WorldID.available(on: .now).filter { allowed($0) }.shuffled()
            if pool.isEmpty { pool = WorldAccess.freeWorlds.shuffled() }
            if pool.first == current, pool.count > 1 {
                pool.swapAt(0, 1)
            }
            bag = pool
        }
        current = bag.removeFirst()
    }
}

extension Color {
    /// 0xRRGGBB literal palette colors (worlds commit to absolute looks).
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
