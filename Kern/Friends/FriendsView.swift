import KernCore
import SwiftUI
import TetherKit

/// "Play with friends": host a lobby (or join one by code), everybody races
/// the same puzzle, and a par-normalized scoreboard updates live. Friends join
/// from the invite link in any browser, so an Android phone works too.
/// Game Center, the daily leaderboard and achievements are untouched: a race
/// is free play and never submits a score.
struct FriendsView: View {
    let world: World
    let dictionary: WordDictionary

    @State private var model: RaceModel
    @AppStorage("kern.friends.name") private var storedName = ""
    @State private var codeInput = ""
    @State private var pickMode: GameMode = .wheel
    @State private var pickDaily = false
    @State private var busy = false
    @State private var confirmLeave = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @FocusState private var codeFocused: Bool

    init(world: World, dictionary: WordDictionary, model: RaceModel? = nil) {
        self.world = world
        self.dictionary = dictionary
        let stored = UserDefaults.standard.string(forKey: "kern.friends.name") ?? ""
        _model = State(initialValue: model ?? RaceModel(
            displayName: stored.isEmpty ? String(localized: "Player") : stored, dictionary: dictionary))
    }

    var body: some View {
        ZStack {
            WorldSceneView(world: model.session.map { WorldCatalog.world(for: $0.board.world) } ?? world)
                .ignoresSafeArea()
            switch model.phase {
            case .menu: menu
            case .lobby: lobby
            case .racing: race
            }
        }
        .navigationTitle(Text("Play with friends"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationBarBackButtonHidden(model.phase != .menu)
        .toolbar {
            if model.phase != .menu {
                ToolbarItem(placement: .topBarLeading) {
                    Button { confirmLeave = true } label: {
                        Label("Leave", systemImage: "chevron.backward")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(world.tileFace)
                    }
                    .accessibilityIdentifier("friends.leave")
                }
            }
            if model.phase == .racing, let session = model.session, session.finalScore == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.backToLobby() } label: {
                        Image(systemName: "person.2").foregroundStyle(world.tileFace.opacity(0.9))
                    }
                    .accessibilityLabel(Text("Lobby"))
                    .accessibilityIdentifier("friends.toLobby")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { session.requestHint() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "lightbulb.max")
                            Text(verbatim: "\(session.hintsRemaining)")
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                        }
                    }
                    .disabled(session.hintsRemaining == 0)
                    .foregroundStyle(world.tileFace.opacity(0.9))
                    .accessibilityLabel(Text("Hint, \(session.hintsRemaining) remaining"))
                    .accessibilityIdentifier("game.hint")
                }
            }
        }
        .confirmationDialog(Text("Leave this lobby?"), isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) {
                Task { await model.leave(); dismiss() }
            }
            Button("Stay", role: .cancel) {}
        }
        // The scored clock runs only while the board is in front of the player.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if model.phase == .racing { model.session?.setAway(phase != .active) }
        }
        .onChange(of: model.session?.board.world) { _, _ in
            if let s = model.session { MusicEngine.shared.start(world: WorldCatalog.world(for: s.board.world)) }
        }
        .onDisappear { Task { await model.leave() } }
    }

    // MARK: - Menu

    private var menu: some View {
        FitsOrScrolls {
            VStack(spacing: 18) {
                Image(systemName: "person.2.wave.2.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(world.tileFace)
                    .accessibilityHidden(true)
                Text("Race the same puzzle")
                    .font(.system(size: 28, weight: .medium, design: .serif))
                    .foregroundStyle(world.tileFace)
                Text("Friends join from a link in any browser, iPhone or Android. Everyone gets the same board and the same par.")
                    .font(.callout).multilineTextAlignment(.center)
                    .foregroundStyle(world.tileFace.opacity(0.75))

                VStack(spacing: 12) {
                    TextField("Your name", text: $storedName)
                        .textFieldStyle(.plain).padding(12)
                        .background(world.tileFace, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(world.tileInk)
                        .submitLabel(.done)
                        .accessibilityIdentifier("friends.name")
                    bigButton(Text("Host a game"), "link", filled: true, id: "friends.host") {
                        Task { await begin { await $0.host() } }
                    }
                    HStack(spacing: 10) {
                        TextField("CODE", text: $codeInput)
                            .textFieldStyle(.plain).multilineTextAlignment(.center)
                            .font(.system(size: 22, weight: .heavy, design: .monospaced)).kerning(4)
                            .autocorrectionDisabled().textInputAutocapitalization(.characters)
                            .focused($codeFocused)
                            .padding(10)
                            .background(world.tileFace, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(world.tileInk)
                            .onSubmit(joinTapped)
                            .accessibilityIdentifier("friends.code")
                        Button(action: joinTapped) {
                            Text("Join").font(.headline).padding(.vertical, 12).padding(.horizontal, 22)
                                .background(FriendsStyle.accentDeep, in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .disabled(busy || RelayClient.normalize(code: codeInput).count < 4)
                        .opacity(RelayClient.normalize(code: codeInput).count < 4 ? 0.5 : 1)
                        .accessibilityIdentifier("friends.join")
                    }
                }
                .frame(maxWidth: 380)

                if busy { ProgressView().tint(world.tileFace) }
                if let failure = model.failure { failureBanner(failure) }
                Text("Everything else in Kern keeps working offline.")
                    .font(.footnote).foregroundStyle(world.tileFace.opacity(0.55))
            }
            .padding(24).frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
    }

    private func joinTapped() {
        guard RelayClient.normalize(code: codeInput).count >= 4 else { return }
        Task { await begin { await $0.join(code: codeInput) } }
    }

    private func begin(_ action: (RaceModel) async -> Void) async {
        busy = true
        let name = storedName.trimmingCharacters(in: .whitespaces)
        await model.lobby.rename(name.isEmpty ? String(localized: "Player") : String(name.prefix(16)))
        await action(model)
        busy = false
    }

    @ViewBuilder
    private func failureBanner(_ failure: RaceModel.Failure) -> some View {
        Label {
            switch failure {
            case .offline: Text("Couldn't reach the lobby. Check your connection and try again.")
            case .full: Text("That lobby is full.")
            case .lobbyGone: Text("The connection to the lobby was lost.")
            }
        } icon: { Image(systemName: "wifi.exclamationmark") }
            .font(.footnote.weight(.medium))
            .foregroundStyle(world.tileFace)
            .padding(12).frame(maxWidth: 380)
            .background(Color.red.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityIdentifier("friends.error")
    }

    // MARK: - Lobby

    private var lobby: some View {
        FitsOrScrolls {
            VStack(spacing: 16) {
                if let failure = model.failure { failureBanner(failure) }
                if model.isReconnecting {
                    Label("Reconnecting…", systemImage: "wifi.exclamationmark")
                        .font(.footnote).foregroundStyle(world.tileFace.opacity(0.8))
                }
                card {
                    VStack(spacing: 12) {
                        Text("LOBBY CODE").font(.caption.weight(.semibold)).kerning(1.5)
                            .foregroundStyle(world.tileInk.opacity(0.55))
                        Text(verbatim: model.code ?? "······")
                            .font(.system(size: 40, weight: .heavy, design: .monospaced)).kerning(6)
                            .accessibilityIdentifier("friends.lobbyCode")
                        if let url = model.inviteURL {
                            if let qr = Lobby.qrImage(for: url.absoluteString) {
                                Image(decorative: qr, scale: 1).interpolation(.none).resizable().scaledToFit()
                                    .padding(8).background(.white, in: RoundedRectangle(cornerRadius: 12))
                                    .frame(width: 150, height: 150)
                                    .accessibilityHidden(true)
                            }
                            ShareLink(item: url, message: Text("Race me in Kern!")) {
                                Label("Share invite link", systemImage: "square.and.arrow.up")
                                    .font(.callout.weight(.semibold))
                                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .background(FriendsStyle.accent.opacity(0.2), in: Capsule())
                            }
                            .accessibilityIdentifier("friends.share")
                        }
                    }
                    .foregroundStyle(world.tileInk)
                }
                card { roster }
                if model.isHost { hostControls } else {
                    Text("Waiting for the host to start…")
                        .font(.callout).foregroundStyle(world.tileFace.opacity(0.8))
                        .padding(.top, 4)
                }
                if model.session != nil {
                    Button { model.resumeRace() } label: {
                        Text("Back to the puzzle").font(.callout.weight(.semibold))
                            .foregroundStyle(world.tileFace)
                            .padding(.vertical, 10).padding(.horizontal, 20)
                            .background(world.tileFace.opacity(0.15), in: Capsule())
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("friends.resume")
                }
            }
            .padding(24).frame(maxWidth: 480).frame(maxWidth: .infinity)
        }
    }

    private var roster: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PLAYERS").font(.caption.weight(.semibold)).kerning(1.5)
                .foregroundStyle(world.tileInk.opacity(0.55))
            ForEach(model.lobby.peers) { p in
                HStack {
                    Circle().fill(p.id == model.lobby.hostId ? FriendsStyle.accent : world.tileInk.opacity(0.25))
                        .frame(width: 9, height: 9)
                    Group {
                        let name = RaceRules.displayName(p.name)
                        if p.id == model.myId { Text("\(name) (you)") } else { Text(verbatim: name) }
                    }
                    .lineLimit(1)
                    Spacer()
                    if p.id == model.lobby.hostId {
                        Text("Host").font(.caption).foregroundStyle(world.tileInk.opacity(0.6))
                    }
                }
                .font(.callout).foregroundStyle(world.tileInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("friends.roster")
    }

    private var hostControls: some View {
        card {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    ForEach(GameMode.allCases, id: \.self) { mode in
                        Button { pickMode = mode } label: {
                            Text(modeName(mode)).font(.callout.weight(.semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .background(pickMode == mode ? FriendsStyle.accentDeep : world.tileInk.opacity(0.08),
                                            in: RoundedRectangle(cornerRadius: 10))
                                .foregroundStyle(pickMode == mode ? Color.white : world.tileInk)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(pickMode == mode ? .isSelected : [])
                        .accessibilityIdentifier("friends.mode.\(mode.rawValue)")
                    }
                }
                Picker("Puzzle", selection: $pickDaily) {
                    Text("Fresh puzzle").tag(false)
                    Text("Today's daily").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("friends.source")
                bigButton(model.lobby.peers.count >= 2 ? Text("Start race") : Text("Waiting for players…"),
                          "flag.checkered", filled: true, id: "friends.start") {
                    model.startRound(mode: pickMode, daily: pickDaily)
                }
                .disabled(model.lobby.peers.count < 2)
                .opacity(model.lobby.peers.count < 2 ? 0.55 : 1)
            }
        }
    }

    // MARK: - Race

    @ViewBuilder
    private var race: some View {
        if let session = model.session {
            VStack(spacing: 0) {
                RaceBar(model: model, world: WorldCatalog.world(for: session.board.world).friendsTinted())
                playView(session)
                    .opacity(session.isPaused ? 0 : 1)
                    .allowsHitTesting(!session.isPaused)
                    .accessibilityHidden(session.isPaused)
            }
            .environment(\.raceModel, model)
            .id(model.round)
        } else {
            VStack(spacing: 12) {
                ProgressView().tint(world.tileFace)
                Text("Loading puzzle…").foregroundStyle(world.tileFace.opacity(0.8))
            }
            .accessibilityIdentifier("game.loading")
        }
    }

    @ViewBuilder
    private func playView(_ session: GameSession) -> some View {
        let w = WorldCatalog.world(for: session.board.world).friendsTinted()
        // The host can start the next puzzle from the card; guests wait for it.
        let next: (() -> Void)? = model.isHost ? { model.startRound(mode: session.mode, daily: false) } : nil
        let title = String(localized: "Next puzzle")
        switch session.mode {
        case .chain: ChainPlayView(session: session, world: w, continueTitle: title, onContinue: next)
        case .wheel: WheelPlayView(session: session, world: w, continueTitle: title, onContinue: next)
        case .search: SearchPlayView(session: session, world: w, continueTitle: title, onContinue: next)
        }
    }

    // MARK: - Pieces

    private func modeName(_ mode: GameMode) -> String {
        switch mode {
        case .wheel: String(localized: "Wheel")
        case .search: String(localized: "Search")
        case .chain: String(localized: "Chain")
        }
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content().padding(16).frame(maxWidth: .infinity)
            .background(world.tileFace, in: RoundedRectangle(cornerRadius: 20))
    }

    private func bigButton(_ title: Text, _ icon: String, filled: Bool, id: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { Image(systemName: icon); title }
                .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(filled ? AnyShapeStyle(LinearGradient(
                    colors: [FriendsStyle.accent, FriendsStyle.accentDeep], startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(world.tileFace.opacity(0.2)), in: RoundedRectangle(cornerRadius: 16))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}
