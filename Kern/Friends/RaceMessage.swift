import Foundation
import TetherKit

/// The wire format shared with `Tether/web/public/kern/net.js`. One flat JSON
/// object per message with a `k` discriminator; unknown kinds decode to
/// `.unknown` so a newer client never breaks an older one.
///
///     {"k":"kn-start","round":1,"mode":"wheel","world":"ocean","seed":"123…","daily":false}
///     {"k":"kn-prog","round":1,"pts":12,"n":5,"done":false,"ms":41230}
///
/// `seed` is a decimal u64 string (JSON numbers lose precision past 2^53).
/// `ms` is played milliseconds; every client turns (pts, ms) into a score with
/// the same par-normalized formula, so scoreboards agree.
enum RaceMessage: GameMessage, Equatable {
    case start(RaceConfig)
    case progress(RaceProgress)
    case unknown(String)

    private enum K: String, CodingKey { case k, round, mode, world, seed, daily, pts, n, done, ms }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        switch try c.decode(String.self, forKey: .k) {
        case "kn-start":
            self = .start(RaceConfig(
                round: try c.decode(Int.self, forKey: .round),
                mode: try c.decode(String.self, forKey: .mode),
                world: try c.decode(String.self, forKey: .world),
                seed: try c.decode(String.self, forKey: .seed),
                daily: try c.decodeIfPresent(Bool.self, forKey: .daily) ?? false))
        case "kn-prog":
            self = .progress(RaceProgress(
                round: try c.decode(Int.self, forKey: .round),
                points: try c.decode(Int.self, forKey: .pts),
                words: try c.decode(Int.self, forKey: .n),
                done: try c.decode(Bool.self, forKey: .done),
                ms: try c.decode(Int.self, forKey: .ms)))
        case let other:
            self = .unknown(other)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        switch self {
        case .start(let s):
            try c.encode("kn-start", forKey: .k)
            try c.encode(s.round, forKey: .round)
            try c.encode(s.mode, forKey: .mode)
            try c.encode(s.world, forKey: .world)
            try c.encode(s.seed, forKey: .seed)
            try c.encode(s.daily, forKey: .daily)
        case .progress(let p):
            try c.encode("kn-prog", forKey: .k)
            try c.encode(p.round, forKey: .round)
            try c.encode(p.points, forKey: .pts)
            try c.encode(p.words, forKey: .n)
            try c.encode(p.done, forKey: .done)
            try c.encode(p.ms, forKey: .ms)
        case .unknown(let k):
            try c.encode(k, forKey: .k)
        }
    }
}

/// What the host decided: the one puzzle everybody races.
struct RaceConfig: Equatable, Sendable {
    var round: Int
    var mode: String
    var world: String
    var seed: String
    var daily: Bool
}

/// One racer's public state. Points and played-milliseconds are all anyone needs
/// to score them against the shared par.
struct RaceProgress: Equatable, Sendable {
    var round: Int
    var points: Int
    var words: Int
    var done: Bool
    var ms: Int
}
