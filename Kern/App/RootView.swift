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

    private static func value(for flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
}

struct RootView: View {
    @State private var dictionary = try? WordDictionary()
    @State private var selectedWorldID = ScreenshotMode.worldOverride ?? WorldID.ofDay(.now)
    @State private var path = [GameMode]()
    @State private var showSettings = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var world: World { WorldCatalog.world(for: selectedWorldID) }
    /// iPad breathes bigger: the phone-sized column reads lost on a 13" canvas.
    private var isRegular: Bool { sizeClass == .regular }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                WorldSceneView(world: world)
                    .ignoresSafeArea()
                content
            }
            .navigationDestination(for: GameMode.self) { mode in
                if let dictionary {
                    GameHostView(mode: mode, world: world, dictionary: dictionary)
                }
            }
        }
        .tint(world.accent)
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onAppear(perform: applyLaunchRouteIfPresent)
        .task { MusicEngine.shared.start(world: world) }
        .onChange(of: selectedWorldID) {
            MusicEngine.shared.start(world: world)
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

    private func modeButton(_ mode: GameMode, symbol: String, title: String) -> some View {
        Button {
            path.append(mode)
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
                ForEach(WorldCatalog.available()) { candidate in
                    Button {
                        selectedWorldID = candidate.id
                    } label: {
                        Text(candidate.displayName)
                            .font(.footnote.weight(.medium))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 14)
                            .background(
                                candidate.id == selectedWorldID
                                    ? candidate.accent.opacity(0.9)
                                    : candidate.backgroundMid.opacity(0.8),
                                in: Capsule())
                            .foregroundStyle(
                                candidate.id == selectedWorldID
                                    ? candidate.tileInk : candidate.tileFace)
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
        case "wheel": path = [.wheel]
        case "search": path = [.search]
        case "chain": path = [.chain]
        case "settings": showSettings = true
        default: break
        }
    }
}

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("kern.music.enabled") private var musicEnabled = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $musicEnabled) {
                        Text("Music")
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
