import KernCore
import MillerKit
import MillerSuite
import SwiftUI

/// Gated screenshot-capture flow. The capture pipeline launches the app with
/// `-KernLaunchRoute <scene>` to land on a specific App Store screen. Reading
/// only a launch argument keeps this side-effect-free: it touches no
/// keychain, network, or real user state — so it ships, un-#if'd.
enum ScreenshotMode {
    static let launchFlag = "-KernLaunchRoute"
    static var isActive: Bool { scene != nil }
    static var scene: String? { value(for: launchFlag) }

    /// Pin the world for stable captures (world-of-day varies): `-KernWorld ocean`.
    static var worldOverride: WorldID? {
        value(for: "-KernWorld").flatMap(WorldID.init(rawValue:))
    }

    /// Auto-solve the first N findable words so boards capture mid-play —
    /// real engine, real board, honest state: `-KernDemoSolve 4`.
    /// A large value plus Chain's auto-complete stages the celebration card.
    static var demoSolveCount: Int? {
        value(for: "-KernDemoSolve").flatMap(Int.init)
    }

    /// Fire a real hint shortly after launch so captures (and QA) can watch
    /// the word-trace animation: `-KernDemoHint 1`.
    static var demoHint: Bool {
        value(for: "-KernDemoHint") != nil
    }

    static func value(
        for flag: String, in args: [String] = ProcessInfo.processInfo.arguments
    ) -> String? {
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
}

struct RootView: View {
    /// The daily is the competition; free play is the couch. Both always open.
    enum Route: Hashable {
        case daily(GameMode)
        case free(GameMode)
        /// Race the same puzzle with friends over the Tether relay.
        case friends
    }

    @State private var dictionary = try? WordDictionary()
    /// "shuffle" or a WorldID rawValue. Shuffle is the default experience.
    @AppStorage("kern.world.selection") private var storedSelection = "shuffle"
    @State private var shuffler = WorldShuffler.shared
    @State private var packs = WorldPackStore.shared
    @State private var packRequest: WorldPacksRequest?
    @State private var path = [Route]()
    @State private var showSettings = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var isShuffling: Bool { storedSelection == "shuffle" }

    private var world: World {
        if let pinned = ScreenshotMode.worldOverride {
            return WorldCatalog.world(for: pinned)
        }
        // A saved world the player no longer owns (refund, lapsed Player Won)
        // shows a free one instead, without forgetting the choice.
        if let fixed = WorldID(rawValue: storedSelection) {
            return WorldCatalog.world(for: packs.effective(fixed))
        }
        return WorldCatalog.world(for: packs.effective(shuffler.current))
    }
    /// iPad breathes bigger: the phone-sized column reads lost on a 13" canvas.
    private var isRegular: Bool { sizeClass == .regular }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                WorldSceneView(world: world)
                    .ignoresSafeArea()
                content
            }
            .navigationDestination(for: Route.self) { route in
                if let dictionary {
                    switch route {
                    case .daily(let mode):
                        GameHostView(mode: mode, world: world, dictionary: dictionary)
                    case .free(let mode):
                        GameHostView(mode: mode, world: world, dictionary: dictionary, isDaily: false)
                    case .friends:
                        FriendsView(world: world, dictionary: dictionary)
                    }
                }
            }
        }
        .tint(world.accent)
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .sheet(item: $packRequest) { asked in
            WorldPacksSheet(isPresented: Binding(get: { packRequest != nil }, set: { if !$0 { packRequest = nil } }), focus: asked.focus)
        }
        .onAppear(perform: applyLaunchRouteIfPresent)
        .task { MusicEngine.shared.start(world: world) }
        .onChange(of: world.id) {
            MusicEngine.shared.start(world: world)
        }
        .onChange(of: path) {
            // Coming home from a daily that committed to its own world:
            // hand the music back to the picked world.
            if path.isEmpty { MusicEngine.shared.start(world: world) }
            if path.isEmpty { PlansOffer.center.calmMoment() } else { PlansOffer.center.startedSomething() }
        }
        .suiteOffer(PlansOffer.center) { WorldPacksSheet(isPresented: PlansOffer.center.presentation) }
        .task(id: "\(path.isEmpty)-\(isShuffling)") {
            // The shuffle drifts while you're home: a new world every little
            // while, each transition riding a musical bar boundary.
            guard path.isEmpty, isShuffling, !ScreenshotMode.isActive else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(75))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 1.2)) {
                    shuffler.advance()
                }
            }
        }
    }

    /// The menu, and the same menu in a scroll view when the window is too
    /// short for it.
    ///
    /// On the Mac this is an iPad app in a window the player can drag to any
    /// shape, including shapes no iPad has. The menu was laid out to fill the
    /// height it was given: squeezed into a short window its buttons collided
    /// and the world picker fell off the bottom with no way to reach it. The
    /// minimum height keeps the roomy, centred layout wherever there is room,
    /// and hands the overflow to the scroll view when there is not.
    private var content: some View {
        GeometryReader { proxy in
            // A short window gets a smaller wordmark and tighter spacing
            // first, so the games are reachable without scrolling at all;
            // the scroll view is what catches whatever still doesn't fit.
            let squat = proxy.size.height < 560
            // A wide canvas (the unfolded iPhone Duo, an iPad on its side)
            // splits into two columns, so the menu keeps its theme picker in
            // view instead of stacking everything past the fold.
            let wide = PlayLayout.isWide(proxy.size)
            ScrollView(.vertical) {
                Group {
                    if wide {
                        wideMenu(squat: squat)
                    } else {
                        menu(squat: squat)
                    }
                }
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.automatic)
        }
    }

    // MARK: Menu pieces (shared by the stacked and the wide menu)

    /// The wordmark practices what it preaches: hand-tightened.
    private func wordmark(squat: Bool) -> some View {
        Text(verbatim: "Kern")
            .font(.system(size: squat ? 44 : (isRegular ? 104 : 64),
                          weight: .medium, design: .serif))
            .kerning(squat ? -2 : (isRegular ? -5 : -3))
            .foregroundStyle(world.tileFace)
            .accessibilityIdentifier("home.wordmark")
    }

    private func tagline(squat: Bool) -> some View {
        Text("Handle letters with care.")
            .font(squat ? .subheadline : (isRegular ? .title3 : .callout))
            .foregroundStyle(world.tileFace.opacity(0.7))
    }

    private func modeStack(squat: Bool) -> some View {
        VStack(spacing: squat ? 8 : 12) {
            Text("Daily Kern — \(Date.now, format: .dateTime.weekday(.wide).month().day())")
                .font(.footnote.smallCaps())
                .foregroundStyle(world.tileFace.opacity(0.6))
                .accessibilityIdentifier("home.dailyHeader")
            modeButton(.wheel, symbol: "circle.hexagongrid",
                       title: String(localized: "Wheel"), squat: squat)
            modeButton(.search, symbol: "square.grid.3x3",
                       title: String(localized: "Search"), squat: squat)
            modeButton(.chain, symbol: "point.topleft.down.to.point.bottomright.curvepath",
                       title: String(localized: "Chain"), squat: squat)
        }
    }

    private var gameCenterRow: some View {
        VStack(spacing: 10) {
            friendsButton
            HStack(spacing: 10) {
                gameCenterButton(
                    symbol: "trophy", title: String(localized: "Leaderboards")
                ) { GameCenterService.shared.showLeaderboards() }
                    .accessibilityIdentifier("home.leaderboards")
                gameCenterButton(
                    symbol: "rosette", title: String(localized: "Achievements")
                ) { GameCenterService.shared.showAchievements() }
                    .accessibilityIdentifier("home.achievements")
            }
        }
    }

    /// Cross-play: race the same puzzle with friends, on iPhone or in a browser.
    private var friendsButton: some View {
        Button { path.append(.friends) } label: {
            HStack(spacing: 6) {
                Image(systemName: "person.2.wave.2")
                    .font(.caption.weight(.semibold))
                Text("Play with friends")
                    .font(isRegular ? .callout.weight(.semibold) : .footnote.weight(.semibold))
            }
            .foregroundStyle(world.tileFace)
            .padding(.vertical, isRegular ? 12 : 9)
            .frame(maxWidth: .infinity)
            .background(FriendsStyle.accentDeep.opacity(0.75), in: Capsule())
            .overlay(Capsule().stroke(FriendsStyle.accent.opacity(0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.friends")
    }

    @ToolbarContentBuilder
    private var settingsToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            SuitePlansButton(owned: packs.ownsSomething, colors: [world.tileFace], onColor: world.tileInk) {
                packRequest = WorldPacksRequest()
            }
        }
        // Without this the toolbar's glass clips the gem's tile and washes the gem out in most themes.
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .foregroundStyle(world.tileFace.opacity(0.8))
            }
            .accessibilityLabel(Text("Settings"))
            .accessibilityIdentifier("home.settings")
        }
    }

    private func menu(squat: Bool) -> some View {
        VStack(spacing: squat ? 14 : 28) {
            Spacer(minLength: squat ? 10 : 24)
            wordmark(squat: squat)
            tagline(squat: squat)
            modeStack(squat: squat)
                .padding(.horizontal, 32)
            gameCenterRow
                .padding(.horizontal, 32)
                .padding(.top, 4)
            Spacer()
            worldPicker

            #if DEBUG
            if UITestMode.isActive { UITestProbeReadout() }
            #endif
        }
        .frame(maxWidth: isRegular ? 820 : 560)
        .frame(maxWidth: .infinity)
        .toolbar { settingsToolbar }
    }

    /// Two columns: the wordmark, tagline and Game Center on the left, the
    /// games on the right, and the theme picker along the bottom where it is
    /// always visible. (The single column put the picker last, below the fold of
    /// a landscape canvas, so the themes could not be reached at all.)
    private func wideMenu(squat: Bool) -> some View {
        VStack(spacing: squat ? 8 : 18) {
            Spacer(minLength: squat ? 6 : 16)
            HStack(alignment: .center, spacing: squat ? 32 : 64) {
                VStack(spacing: squat ? 8 : 16) {
                    wordmark(squat: squat)
                    tagline(squat: squat)
                    gameCenterRow
                        .frame(maxWidth: 380)
                        .padding(.top, squat ? 2 : 8)
                }
                .frame(maxWidth: .infinity)
                modeStack(squat: squat)
                    .frame(maxWidth: 460)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 40)
            Spacer(minLength: squat ? 6 : 16)
            worldPicker

            #if DEBUG
            if UITestMode.isActive { UITestProbeReadout() }
            #endif
        }
        .frame(maxWidth: 1200)
        .frame(maxWidth: .infinity)
        .toolbar { settingsToolbar }
    }

    private func gameCenterButton(
        symbol: String, title: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(isRegular ? .callout.weight(.medium) : .footnote.weight(.medium))
            }
            .foregroundStyle(world.tileFace)
            .padding(.vertical, isRegular ? 12 : 9)
            .frame(maxWidth: .infinity)
            .background(world.accent.opacity(0.22), in: Capsule())
            .overlay(Capsule().stroke(world.accent.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    /// One button per mode: today's daily until it's solved, then the same
    /// button flows into endless boards (the ∞ says so). Mid-daily progress
    /// resumes through the same door.
    private func modeButton(_ mode: GameMode, symbol: String, title: String,
                            squat: Bool = false) -> some View {
        let dailyDone = Progress.shared.dailyScore(mode: mode) != nil
        return Button {
            path.append(dailyDone ? .free(mode) : .daily(mode))
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(squat ? .body : (isRegular ? .title : .title3))
                    .frame(width: squat ? 26 : (isRegular ? 44 : 32))
                Text(title)
                    .font(squat ? .body.weight(.medium)
                          : (isRegular ? .title2.weight(.medium) : .title3.weight(.medium)))
                Spacer()
                if dailyDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(world.accent)
                        .accessibilityLabel(Text("Daily solved"))
                        .accessibilityIdentifier("home.mode.\(mode.rawValue).solvedBadge")
                }
                Image(systemName: dailyDone ? "infinity" : "chevron.right")
                    .font(.footnote)
                    .opacity(0.5)
            }
            .foregroundStyle(world.tileInk)
            .padding(.vertical, squat ? 10 : (isRegular ? 22 : 14))
            .padding(.horizontal, squat ? 14 : (isRegular ? 26 : 18))
            .background(world.tileFace, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.mode.\(mode.rawValue)")
    }

    private var worldPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button {
                    storedSelection = "shuffle"
                    withAnimation(.easeInOut(duration: 0.8)) { shuffler.advance() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "shuffle")
                            .font(.caption2.weight(.bold))
                        Text("Shuffle")
                            .font(.footnote.weight(.medium))
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 14)
                    .background(
                        isShuffling ? world.accent.opacity(0.9) : world.backgroundMid.opacity(0.8),
                        in: Capsule())
                    .foregroundStyle(isShuffling ? world.tileInk : world.tileFace)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isShuffling ? .isSelected : [])
                .accessibilityIdentifier("home.world.shuffle")

                ForEach(WorldCatalog.available()) { candidate in
                    let isCurrent = !isShuffling && candidate.id.rawValue == storedSelection
                    let locked = !packs.isUnlocked(candidate.id)
                    Button {
                        if locked { packRequest = WorldPacksRequest(focus: WorldPack.pack(containing: candidate.id)) } else { storedSelection = candidate.id.rawValue }
                    } label: {
                        HStack(spacing: 5) {
                            if locked {
                                Image(systemName: "lock.fill").font(.caption2.weight(.bold))
                            }
                            Text(candidate.displayName)
                        }
                            .font(.footnote.weight(.medium))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 14)
                            .background(
                                isCurrent
                                    ? candidate.accent.opacity(0.9)
                                    : candidate.backgroundMid.opacity(0.8),
                                in: Capsule())
                            .foregroundStyle(isCurrent ? candidate.tileInk : candidate.tileFace)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                    .accessibilityHint(locked ? Text("Opens the world packs.") : Text(verbatim: ""))
                    .accessibilityIdentifier("home.world.\(candidate.id.rawValue)")
                }
                Button { packRequest = WorldPacksRequest() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.caption2.weight(.bold))
                        Text("World Packs")
                    }
                    .font(.footnote.weight(.medium))
                    .padding(.vertical, 8)
                    .padding(.horizontal, 14)
                    .overlay(Capsule().strokeBorder(world.tileFace.opacity(0.6), lineWidth: 1))
                    .foregroundStyle(world.tileFace)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.worldpacks")
            }
            .padding(.horizontal, 24)
        }
        .padding(.bottom, 12)
    }

    private func applyLaunchRouteIfPresent() {
        switch ScreenshotMode.scene {
        case "wheel": path = [.daily(.wheel)]
        case "search": path = [.daily(.search)]
        case "chain": path = [.daily(.chain)]
        case "settings": showSettings = true
        case "packs": packRequest = WorldPacksRequest()
        default: break
        }
    }
}

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("kern.music.enabled") private var musicEnabled = true
    @AppStorage("kern.sfx.enabled") private var sfxEnabled = true
    @State private var showPacks = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $musicEnabled) {
                        Text("Music")
                    }
                    .accessibilityIdentifier("settings.music")
                    .onChange(of: musicEnabled) {
                        MusicEngine.shared.setEnabled(musicEnabled)
                    }
                    Toggle(isOn: $sfxEnabled) {
                        Text("Sound effects")
                    }
                    .accessibilityIdentifier("settings.sfx")
                    .onChange(of: sfxEnabled) {
                        MusicEngine.shared.setSFXEnabled(sfxEnabled)
                    }
                    Button {
                        Tutorial.reset()
                        dismiss()
                    } label: {
                        Text("Replay the tutorial")
                    }
                    .accessibilityIdentifier("settings.replayTutorial")
                    Button {
                        showPacks = true
                    } label: {
                        Text("Packs and plans")
                    }
                    .accessibilityIdentifier("settings.worldPacks")
                } header: {
                    Text("Game")
                } footer: {
                    Text("Music is generated on your device — no two sessions sound the same.")
                }
                LoveThisAppSection(app: .kern)
                AboutSection(app: .kern)
                // A row of its own, last: always here, for anyone, and well away from the rating row.
                Section { SupportDisclosure(app: .kern, surface: .feedback).accessibilityIdentifier("settings.reportProblem") }
            }
            .sheet(isPresented: $showPacks) { WorldPacksSheet(isPresented: $showPacks) }
            .navigationTitle(Text("Settings"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                    }
                    .accessibilityIdentifier("settings.done")
                }
            }
        }
    }
}
