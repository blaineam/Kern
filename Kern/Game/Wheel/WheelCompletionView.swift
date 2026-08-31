import SwiftUI

/// Full-screen completion card for Wheel mode: the score, how close to par
/// the run landed, and the bonus bank. Presentation only — every number here
/// was decided by the session.
struct WheelCompletionView: View {
    let session: GameSession
    let world: World

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            world.backgroundTop.opacity(0.78)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                Text("Puzzle complete")
                    .font(.footnote.smallCaps())
                    .foregroundStyle(world.tileInk.opacity(0.65))
                Text(verbatim: "\(session.finalScore ?? 0)")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(world.tileInk)
                Text("Quality \(qualityPercent)%")
                    .font(.headline)
                    .foregroundStyle(world.tileInk.opacity(0.85))
                Text("^[\(bonusWordCount) bonus word](inflect: true)")
                    .font(.subheadline)
                    .foregroundStyle(world.tileInk.opacity(0.7))
                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.headline)
                        .foregroundStyle(world.tileInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(world.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .padding(28)
            .frame(maxWidth: 320)
            .background(world.tileFace, in: RoundedRectangle(cornerRadius: 28))
            .padding(24)
        }
    }

    private var qualityPercent: Int {
        Int((session.quality * 100).rounded())
    }

    private var bonusWordCount: Int {
        session.found.filter(\.isBonus).count
    }
}
