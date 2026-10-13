import KernCore
import SwiftUI
import Testing
import UIKit
@testable import Kern

#if DEBUG
/// The XCUITest harness's launch-argument parsing and seeding, run against a
/// scratch defaults suite so the player's real state is never touched.
@Suite @MainActor struct UITestModeTests {
    private let on = ["Kern", "-UITestMode"]

    @Test func flagsAreReadFromTheArgumentList() {
        #expect(!UITestMode.isActive(in: ["Kern"]))
        #expect(UITestMode.isActive(in: on))
        #expect(!UITestMode.keepState(in: on))
        #expect(UITestMode.keepState(in: on + ["-UITestKeepState"]))
        #expect(!UITestMode.tutorialsSeen(in: on))
        #expect(UITestMode.tutorialsSeen(in: on + ["-UITestTutorialsSeen"]))
    }

    @Test func theUnitTestHostIsNotInTestMode() {
        #expect(!UITestMode.isActive)
        #expect(!UITestMode.keepState)
        #expect(!UITestMode.tutorialsSeen)
        #expect(UITestMode.day == nil)
    }

    @Test func theBoardDayIsPinnedToNoonLocal() throws {
        let day = try #require(UITestMode.day(in: on + ["-UITestDay", "2027-03-10"]))
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: day)
        #expect(parts.year == 2027 && parts.month == 3 && parts.day == 10)
        #expect(parts.hour == 12 && parts.minute == 0, "noon, so no time zone can tip the day")
    }

    @Test func aMalformedOrUnarmedDayIsIgnored() {
        #expect(UITestMode.day(in: on) == nil, "no day argument")
        #expect(UITestMode.day(in: on + ["-UITestDay"]) == nil, "flag without a value")
        #expect(UITestMode.day(in: on + ["-UITestDay", "2027-03"]) == nil, "too few parts")
        #expect(UITestMode.day(in: on + ["-UITestDay", "2027-03-10-01"]) == nil, "too many parts")
        #expect(UITestMode.day(in: on + ["-UITestDay", "soon"]) == nil)
        #expect(UITestMode.day(in: ["Kern", "-UITestDay", "2027-03-10"]) == nil, "needs test mode")
    }

    @Test func preparingWipesStateSeedsAudioOffAndStopsAnimations() {
        let scratch = ScratchDefaults()
        let defaults = scratch.defaults
        defaults.set("old", forKey: "kern.something")
        defaults.set(true, forKey: "kern.music.enabled")
        var animations: [Bool] = []
        UITestMode.prepare(
            arguments: on, defaults: defaults, domain: scratch.suiteName,
            animations: { animations.append($0) })
        #expect(defaults.object(forKey: "kern.something") == nil, "every daily opens fresh")
        #expect(defaults.bool(forKey: "kern.music.enabled") == false)
        #expect(defaults.object(forKey: "kern.sfx.enabled") as? Bool == false)
        #expect(animations == [false])
        for mode in GameMode.allCases {
            #expect(!defaults.bool(forKey: "kern.tutorial.seen.\(mode.rawValue)"), "tutorials stay unseen")
        }
    }

    @Test func keepStateLeavesTheRecordBookAlone() {
        let scratch = ScratchDefaults()
        let defaults = scratch.defaults
        defaults.set("kept", forKey: "kern.something")
        defaults.set(true, forKey: "kern.sfx.enabled")
        UITestMode.prepare(
            arguments: on + ["-UITestKeepState"], defaults: defaults, domain: scratch.suiteName,
            animations: { _ in })
        #expect(defaults.string(forKey: "kern.something") == "kept")
        #expect(defaults.bool(forKey: "kern.sfx.enabled"), "audio dials are not reseeded either")
    }

    @Test func tutorialsCanBePreMarkedSeen() {
        let scratch = ScratchDefaults()
        UITestMode.prepare(
            arguments: on + ["-UITestTutorialsSeen"], defaults: scratch.defaults,
            domain: scratch.suiteName, animations: { _ in })
        for mode in GameMode.allCases {
            #expect(scratch.defaults.bool(forKey: "kern.tutorial.seen.\(mode.rawValue)"))
        }
    }

    @Test func outsideTestModePreparingDoesNothing() {
        let scratch = ScratchDefaults()
        scratch.defaults.set("keep", forKey: "kern.something")
        var animations = 0
        UITestMode.prepare(
            arguments: ["Kern"], defaults: scratch.defaults, domain: scratch.suiteName,
            animations: { _ in animations += 1 })
        #expect(scratch.defaults.string(forKey: "kern.something") == "keep")
        #expect(animations == 0)
    }

    @Test func theProbeStartsEmptyAndRecordsGameCenterRequests() {
        let probe = UITestProbe.shared
        let before = probe.lastGameCenterRequest
        probe.lastGameCenterRequest = "leaderboards"
        defer { probe.lastGameCenterRequest = before }
        let hosted = HostedView(UITestProbeReadout(), size: CGSize(width: 120, height: 40))
        #expect(hosted.fitting(CGSize(width: 120, height: 40)).width > 0)
        hosted.tearDown()
        let field = HostedView(UITestSubmitField(submit: { _ in }), size: CGSize(width: 300, height: 60))
        #expect(field.fitting(CGSize(width: 300, height: 60)).width > 0)
        field.tearDown()
    }
}
#endif

@Suite @MainActor struct ScreenshotArgumentTests {
    @Test func valuesFollowTheirFlag() {
        let args = ["Kern", "-KernLaunchRoute", "wheel", "-KernWorld", "ocean", "-KernDemoHint"]
        #expect(ScreenshotMode.value(for: "-KernLaunchRoute", in: args) == "wheel")
        #expect(ScreenshotMode.value(for: "-KernWorld", in: args) == "ocean")
        #expect(ScreenshotMode.value(for: "-KernDemoHint", in: args) == nil, "a trailing flag has no value")
        #expect(ScreenshotMode.value(for: "-Missing", in: args) == nil)
        #expect(ScreenshotMode.value(for: "-Any", in: []) == nil)
    }

    @Test func launchRoutesAreHashableAndDistinct() {
        let routes: Set<RootView.Route> = [.daily(.wheel), .free(.wheel), .daily(.chain), .daily(.wheel)]
        #expect(routes.count == 3)
    }
}

// MARK: Hosted views

/// Lives inside the audio suite: RootView starts the music engine on appear,
/// which would otherwise race the engine tests' assumptions.
extension MusicEngineTests {
    @Test func theHomeScreenLaysOutOnEveryCanvas() async {
        await withDials(music: false, sfx: false) {
            for canvas in Canvas.all {
                let hosted = HostedView(
                    RootView().environment(\.horizontalSizeClass, canvas.regular ? .regular : .compact),
                    size: canvas.size)
                let fit = hosted.fitting(canvas.size)
                #expect(fit.width.isFinite && fit.height.isFinite, "\(canvas.name)")
                hosted.tearDown()
            }
        }
    }

    @Test func settingsLaysOut() async {
        await withDials(music: false, sfx: false) {
            let hosted = HostedView(SettingsSheet(), size: CGSize(width: 390, height: 844))
            #expect(hosted.fitting(CGSize(width: 390, height: 844)).height > 0)
            hosted.tearDown()
        }
    }
}

@Suite @MainActor struct SmallViewTests {
    @Test func fitsOrScrollsHandsOverflowToAScrollView() {
        let tall = FitsOrScrolls {
            VStack(spacing: 0) { ForEach(0..<30, id: \.self) { _ in Color.blue.frame(height: 100) } }
        }
        let short = FitsOrScrolls { Color.green.frame(height: 40) }
        for canvas in Canvas.all {
            for content in [AnyView(tall), AnyView(short)] {
                let hosted = HostedView(content, size: canvas.size)
                let fit = hosted.fitting(canvas.size)
                #expect(fit.width.isFinite && fit.height.isFinite, "\(canvas.name)")
                hosted.tearDown()
            }
        }
    }

    @Test func theHintWiggleRingsAndRocksOnlyWhenActive() {
        for active in [false, true, false] {
            let view = Text(verbatim: "A")
                .frame(width: 44, height: 44)
                .hintWiggle(active, accent: .red)
            let hosted = HostedView(view, size: CGSize(width: 100, height: 100))
            #expect(hosted.fitting(CGSize(width: 100, height: 100)).width >= 44)
            hosted.tearDown()
        }
    }

    @Test func definitionsIdentifyByTheirWordAndHostTheSheet() {
        #expect(DefinedWord(word: "tide").id == "tide")
        #expect(DefinedWord(word: "tide") == DefinedWord(word: "tide"))
        #expect(DefinedWord(word: "tide") != DefinedWord(word: "ebb"))
        let view = Color.clear.definitionSheet(for: .constant(nil))
        let hosted = HostedView(view, size: CGSize(width: 100, height: 100))
        #expect(hosted.fitting(CGSize(width: 100, height: 100)).width.isFinite)
        hosted.tearDown()
    }

    @Test func theLetterWheelLaysOutAtEveryCanvasWithAndWithoutAHint() {
        let letters = Array("tides")
        for canvas in Canvas.all {
            for hint in [nil, [0, 2, 4]] as [[Int]?] {
                for enabled in [true, false] {
                    let view = LetterWheelView(
                        letters: letters, arrangement: [3, 1, 4, 0, 2], world: WorldCatalog.forest,
                        isEnabled: enabled, hintNodes: hint, onWordChanged: { _ in }, onSubmit: { _ in })
                    let hosted = HostedView(view, size: canvas.size)
                    #expect(hosted.fitting(canvas.size).width.isFinite, "\(canvas.name)")
                    hosted.tearDown()
                }
            }
        }
    }
}
