import KernCore
import SwiftUI

private struct RaceModelKey: EnvironmentKey { static let defaultValue: RaceModel? = nil }
extension EnvironmentValues {
    /// Set while a puzzle is being raced; the completion card swaps its record
    /// book for the scoreboard and sends "Home" back to the lobby.
    var raceModel: RaceModel? {
        get { self[RaceModelKey.self] }
        set { self[RaceModelKey.self] = newValue }
    }
}

/// Fixed chrome accent for the friends screens: a calm teal, never gold, whatever
/// the world behind it.
enum FriendsStyle {
    static let accent = Color(hex: 0x35C4B5)
    static let accentDeep = Color(hex: 0x2A8F96)
}

/// Par-normalized scoreboard rows, used live in the race bar and final on the card.
struct RaceStandingsList: View {
    let model: RaceModel
    let world: World

    var body: some View {
        VStack(spacing: 6) {
            ForEach(model.standings) { row in
                HStack(spacing: 8) {
                    Text(verbatim: row.rank.map { "\($0)" } ?? "·")
                        .font(.footnote.weight(.bold)).monospacedDigit()
                        .frame(width: 18)
                        .foregroundStyle(world.tileInk.opacity(0.55))
                    VStack(alignment: .leading, spacing: 1) {
                        Group {
                            if row.isMe { Text("\(row.name) (you)") } else { Text(verbatim: row.name) }
                        }
                        .font(.callout.weight(row.isMe ? .bold : .medium))
                        .lineLimit(1)
                        Group {
                            if row.progress.done {
                                Text("\(row.progress.points) pts · \(row.progress.words) words")
                            } else {
                                Text("Playing · \(row.progress.points) pts")
                            }
                        }
                            .font(.caption2).foregroundStyle(world.tileInk.opacity(0.6))
                    }
                    Spacer(minLength: 4)
                    Text(verbatim: "\(row.score)")
                        .font(.callout.weight(.semibold)).monospacedDigit()
                        .opacity(row.progress.done ? 1 : 0.55)
                }
                .foregroundStyle(world.tileInk)
                .padding(.vertical, 6).padding(.horizontal, 10)
                .background(row.isMe ? FriendsStyle.accent.opacity(0.18) : world.tileInk.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 10))
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("race.standings")
    }
}

/// A slim live strip above the board: each racer's name and running score.
struct RaceBar: View {
    let model: RaceModel
    let world: World

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.standings) { row in
                    HStack(spacing: 6) {
                        if row.progress.done {
                            Image(systemName: "checkmark.circle.fill").font(.caption)
                                .foregroundStyle(FriendsStyle.accent)
                        }
                        Text(verbatim: row.name).font(.caption.weight(row.isMe ? .bold : .medium)).lineLimit(1)
                        Text(verbatim: "\(row.score)").font(.caption.weight(.semibold)).monospacedDigit()
                    }
                    .foregroundStyle(world.tileInk)
                    .padding(.vertical, 6).padding(.horizontal, 12)
                    .background(world.tileFace.opacity(row.isMe ? 1 : 0.85), in: Capsule())
                    .overlay(Capsule().stroke(FriendsStyle.accent, lineWidth: row.isMe ? 1.5 : 0))
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
        }
        .accessibilityIdentifier("race.bar")
    }
}

extension World {
    /// The same world with the friends accent: race screens never show a gold or
    /// yellow accent, whichever world the puzzle was drawn from.
    func friendsTinted() -> World {
        World(id: id, displayName: displayName,
              backgroundTop: backgroundTop, backgroundMid: backgroundMid, backgroundBottom: backgroundBottom,
              tileFace: tileFace, tileInk: tileInk, accent: FriendsStyle.accent,
              musicRoot: musicRoot, musicScale: musicScale, tempo: tempo, melodyVoice: melodyVoice)
    }
}
