import SwiftUI

/// The pause screen, shared by all three modes: the clock is stopped, the
/// board is gone, and the only two ways out are Resume and the menu.
///
/// The board being gone is the point. Elapsed time is half of every score, so
/// a pause that left the grid on screen would be free study time — think for a
/// minute at no cost, then resume and cash in. Hiding it (the host draws the
/// play view at zero opacity, with hit-testing and VoiceOver off) makes a
/// pause worth exactly what it should be: a stopped clock and nothing to look
/// at. The world scene keeps living behind the card, because the world never
/// knew anything about the puzzle.
struct PauseOverlay: View {
    let world: World
    /// Playing time banked so far, already excluding this pause.
    let elapsed: TimeInterval
    let onResume: () -> Void
    let onExit: () -> Void

    var body: some View {
        ZStack {
            world.backgroundTop.opacity(0.72)
                .ignoresSafeArea()
            FitsOrScrolls {
                VStack(spacing: 18) {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(world.accent)
                        .accessibilityHidden(true)
                    Text("Paused")
                        .accessibilityIdentifier("pause.card")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(world.tileInk)

                    HStack(spacing: 8) {
                        Text("Time")
                            .font(.footnote.smallCaps())
                            .foregroundStyle(world.tileInk.opacity(0.6))
                        Text(verbatim: timeText)
                            .accessibilityIdentifier("pause.time")
                            .font(.callout.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(world.tileInk)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 18)
                    .background(world.tileInk.opacity(0.06), in: Capsule())

                    Text("Your clock is stopped and the board is hidden until you resume.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(world.tileInk.opacity(0.7))

                    VStack(spacing: 10) {
                        Button(action: onResume) {
                            Text("Resume")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(world.tileInk)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(world.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("pause.resume")
                        Button(action: onExit) {
                            Text("Back to main menu")
                                .font(.callout.weight(.medium))
                                .foregroundStyle(world.tileInk.opacity(0.7))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("pause.exit")
                    }
                    .padding(.top, 2)
                }
                .padding(26)
                .frame(maxWidth: 340)
                .background(world.tileFace, in: RoundedRectangle(cornerRadius: 28))
                .padding(24)
            }
        }
        .accessibilityAddTraits(.isModal)
    }

    private var timeText: String {
        Duration.seconds(max(0, elapsed)).formatted(
            .time(pattern: elapsed >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}
