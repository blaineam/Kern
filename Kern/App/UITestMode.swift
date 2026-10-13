#if DEBUG
import KernCore
import SwiftUI
import UIKit

/// DEBUG-only harness for the KernUITests XCUITest suite, switched on by the
/// `-UITestMode` launch argument. None of this exists in a Release build:
/// the file is compiled out, and every call site is wrapped in `#if DEBUG`.
///
/// What test mode makes deterministic:
/// - **State**: the app's defaults domain is wiped at launch (unless
///   `-UITestKeepState`), so every daily is open, every tutorial unseen and
///   the record book empty. Music and sound effects are seeded off.
///   `-UITestTutorialsSeen` marks every tutorial seen so cards stay out of the way.
/// - **Boards**: `-UITestDay yyyy-MM-dd` pins the day the daily boards are
///   generated from, so the test bundle can compute the same boards with KernCore.
/// - **Motion**: UIKit animations off; the world scenery and tutorial demos
///   render one still frame instead of a continuous timeline.
/// - **Game Center**: never authenticates; the Leaderboards/Achievements
///   buttons record the request in `UITestProbe` instead of raising system UI.
/// - **Input**: Wheel and Chain show a small text field that feeds typed words
///   through the views' own submit paths (XCUITest can't draw a multi-segment
///   path through the wheel).
///
/// Launch-argument screenshot staging (`ScreenshotMode`) is separate and untouched.
enum UITestMode {
    static let flag = "-UITestMode"

    private static var arguments: [String] { ProcessInfo.processInfo.arguments }

    static var isActive: Bool { isActive(in: arguments) }

    /// Relaunch without wiping defaults — persistence tests.
    static var keepState: Bool { keepState(in: arguments) }

    /// Mark every mode's tutorial as already seen.
    static var tutorialsSeen: Bool { tutorialsSeen(in: arguments) }

    /// The day the daily boards are generated from (noon local, so no time
    /// zone can tip it into a neighbouring day).
    static var day: Date? { day(in: arguments) }

    // The launch-argument readers take the argument list so the parsing can be
    // exercised without relaunching the app.
    static func isActive(in args: [String]) -> Bool { args.contains(flag) }
    static func keepState(in args: [String]) -> Bool { args.contains("-UITestKeepState") }
    static func tutorialsSeen(in args: [String]) -> Bool { args.contains("-UITestTutorialsSeen") }

    static func day(in args: [String], calendar: Calendar = .current) -> Date? {
        guard isActive(in: args), let raw = ScreenshotMode.value(for: "-UITestDay", in: args)
        else { return nil }
        let parts = raw.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(
            from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// Runs once, first thing in `KernApp.init`, before anything reads defaults.
    @MainActor
    static func prepare() {
        prepare(
            arguments: arguments, defaults: .standard,
            domain: Bundle.main.bundleIdentifier, animations: UIView.setAnimationsEnabled)
    }

    /// The seeding itself, against whatever defaults and domain the caller
    /// supplies (the unit tests use a scratch suite and never touch UIKit).
    @MainActor
    static func prepare(
        arguments: [String], defaults: UserDefaults, domain: String?,
        animations: (Bool) -> Void
    ) {
        guard isActive(in: arguments) else { return }
        if !keepState(in: arguments) {
            if let domain { defaults.removePersistentDomain(forName: domain) }
            defaults.set(false, forKey: "kern.music.enabled")
            defaults.set(false, forKey: "kern.sfx.enabled")
        }
        if tutorialsSeen(in: arguments) {
            for mode in GameMode.allCases { Tutorial.markSeen(mode, defaults: defaults) }
        }
        animations(false)
    }
}

/// What the stubbed system surfaces were asked to do, readable by the tests
/// through the `uitest.gc` element.
@MainActor
@Observable
final class UITestProbe {
    static let shared = UITestProbe()
    var lastGameCenterRequest = ""
}

/// The Game Center stub's readout, drawn only in test mode.
struct UITestProbeReadout: View {
    private let probe = UITestProbe.shared

    var body: some View {
        Text(verbatim: probe.lastGameCenterRequest.isEmpty ? "none" : probe.lastGameCenterRequest)
            .font(.system(size: 9))
            .foregroundStyle(.white)
            .accessibilityIdentifier("uitest.gc")
    }
}

/// Test-mode word entry: each whitespace-separated word goes through `submit`,
/// the same function the drag gesture ends in.
struct UITestSubmitField: View {
    let submit: @MainActor (String) -> Void
    @State private var text = ""

    var body: some View {
        TextField(text: $text) { Text(verbatim: "uitest submit") }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
            .frame(maxWidth: 220)
            .accessibilityIdentifier("uitest.submit")
            .onSubmit {
                let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
                text = ""
                for word in words { submit(word) }
            }
    }
}
#endif
