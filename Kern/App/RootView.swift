import KernCore
import MillerKit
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

    private static func value(for flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
}

struct RootView: View {
    /// The daily is the competition; free play is the couch. Both always open.
    enum Route: Hashable {
        case daily(GameMode)
        case free(GameMode)
    }

    @State private var dictionary = try? WordDictionary()
    /// "shuffle" or a WorldID rawValue. Shuffle is the default experience.
    @AppStorage("kern.world.selection") private var storedSelection = "shuffle"
    @State private var shuffler = WorldShuffler.shared
    @State private var path = [Route]()
    @State private var showSettings = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var isShuffling: Bool { storedSelection == "shuffle" }

    private var world: World {
        if let pinned = ScreenshotMode.worldOverride {
            return WorldCatalog.world(for: pinned)
        }
        if let fixed = WorldID(rawValue: storedSelection) {
            return WorldCatalog.world(for: fixed)
        }
        return WorldCatalog.world(for: shuffler.current)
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
                    }
                }
            }
        }
        .tint(world.accent)
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onAppear(perform: applyLaunchRouteIfPresent)
        .task { MusicEngine.shared.start(world: world) }
        .onChange(of: world.id) {
            MusicEngine.shared.start(world: world)
        }
        .onChange(of: path) {
            // Coming home from a daily that committed to its own world:
            // hand the music back to the picked world.
            if path.isEmpty { MusicEngine.shared.start(world: world) }
        }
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

    private var content: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 24)

            // The wordmark practices what it preaches: hand-tightened.
            Text(verbatim: "Kern")
                .font(.system(size: isRegular ? 104 : 64, weight: .medium, design: .serif))
                .kerning(isRegular ? -5 : -3)
                .foregroundStyle(world.tileFace)
            Text("Handle letters with care.")
                .font(isRegular ? .title3 : .callout)
                .foregroundStyle(world.tileFace.opacity(0.7))

            VStack(spacing: 12) {
                Text("Daily Kern — \(Date.now, format: .dateTime.weekday(.wide).month().day())")
                    .font(.footnote.smallCaps())
                    .foregroundStyle(world.tileFace.opacity(0.6))
                modeButton(.wheel, symbol: "circle.hexagongrid", title: String(localized: "Wheel"))
                modeButton(.search, symbol: "square.grid.3x3", title: String(localized: "Search"))
                modeButton(.chain, symbol: "point.topleft.down.to.point.bottomright.curvepath",
                           title: String(localized: "Chain"))
            }
            .padding(.horizontal, 32)

            VStack(spacing: 10) {
                Text("Free play — endless, any world")
                    .font(.footnote.smallCaps())
                    .foregroundStyle(world.tileFace.opacity(0.6))
                HStack(spacing: 10) {
                    freeButton(.wheel, title: String(localized: "Wheel"))
                    freeButton(.search, title: String(localized: "Search"))
                    freeButton(.chain, title: String(localized: "Chain"))
                }
                HStack(spacing: 10) {
                    gameCenterButton(
                        symbol: "trophy", title: String(localized: "Leaderboards")
                    ) { GameCenterService.shared.showLeaderboards() }
                    gameCenterButton(
                        symbol: "rosette", title: String(localized: "Achievements")
                    ) { GameCenterService.shared.showAchievements() }
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 4)

            Spacer()

            worldPicker
        }
        .frame(maxWidth: isRegular ? 820 : 560)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(world.tileFace.opacity(0.8))
                }
                .accessibilityLabel(Text("Settings"))
            }
        }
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

    private func freeButton(_ mode: GameMode, title: String) -> some View {
        Button {
            path.append(.free(mode))
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "infinity")
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(isRegular ? .callout.weight(.medium) : .footnote.weight(.medium))
            }
            .foregroundStyle(world.tileInk)
            .padding(.vertical, isRegular ? 12 : 9)
            .frame(maxWidth: .infinity)
            .background(world.tileFace, in: Capsule())
            .shadow(color: world.backgroundTop.opacity(0.3), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
    }

    private func modeButton(_ mode: GameMode, symbol: String, title: String) -> some View {
        Button {
            path.append(.daily(mode))
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(isRegular ? .title : .title3)
                    .frame(width: isRegular ? 44 : 32)
                Text(title)
                    .font(isRegular ? .title2.weight(.medium) : .title3.weight(.medium))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .opacity(0.5)
            }
            .foregroundStyle(world.tileInk)
            .padding(.vertical, isRegular ? 22 : 14)
            .padding(.horizontal, isRegular ? 26 : 18)
            .background(world.tileFace, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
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

                ForEach(WorldCatalog.available()) { candidate in
                    let isCurrent = !isShuffling && candidate.id.rawValue == storedSelection
                    Button {
                        storedSelection = candidate.id.rawValue
                    } label: {
                        Text(candidate.displayName)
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
                }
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
        default: break
        }
    }
}

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("kern.music.enabled") private var musicEnabled = true
    @AppStorage("kern.sfx.enabled") private var sfxEnabled = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $musicEnabled) {
                        Text("Music")
                    }
                    .onChange(of: musicEnabled) {
                        MusicEngine.shared.setEnabled(musicEnabled)
                    }
                    Toggle(isOn: $sfxEnabled) {
                        Text("Sound effects")
                    }
                    .onChange(of: sfxEnabled) {
                        MusicEngine.shared.setSFXEnabled(sfxEnabled)
                    }
                    Button {
                        Tutorial.reset()
                        dismiss()
                    } label: {
                        Text("Replay the tutorial")
                    }
                } header: {
                    Text("Game")
                } footer: {
                    Text("Music is generated on your device — no two sessions sound the same.")
                }
                LoveThisAppSection(app: .kern)
                AboutSection(app: .kern)
            }
            .navigationTitle(Text("Settings"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                    }
                }
            }
        }
    }
}
