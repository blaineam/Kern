import Foundation
import KernCore
import Observation
import TetherKit

/// One "Play with friends" race: the TetherKit lobby, the typed channel, the
/// shared puzzle, and everyone's live progress. UI renders this; the rules
/// live in `RaceRules` and the scoring in `GameSession` / `Scoring`.
@MainActor @Observable
final class RaceModel {
    enum Phase: Equatable { case menu, lobby, racing }

    let lobby: Lobby
    let dictionary: WordDictionary
    private(set) var phase: Phase = .menu
    private(set) var round = 0
    private(set) var config: RaceConfig?
    private(set) var board: Daily.Board?
    private(set) var session: GameSession?
    private(set) var progress: [Int: RaceProgress] = [:]
    /// True while a board is being generated off the main thread.
    private(set) var loading = false
    /// Mirrors the lobby's connection, plus "never got there" (offline).
    private(set) var failure: Failure?
    /// Peers the lobby has told us about; used to spot joiners and leavers.
    private var knownPeers: Set<Int> = []

    enum Failure: Equatable { case offline, full, lobbyGone }

    @ObservationIgnored private var channel: GameChannel<RaceMessage>?
    @ObservationIgnored private var inbox: Task<Void, Never>?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var lastSent: RaceProgress?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var quietTicks = 0

    init(lobby: Lobby, dictionary: WordDictionary) {
        self.lobby = lobby
        self.dictionary = dictionary
    }

    convenience init(displayName: String, dictionary: WordDictionary, baseURL: URL = FriendsConfig.relayURL) {
        self.init(lobby: Lobby(baseURL: baseURL, displayName: RaceRules.cleanName(displayName)), dictionary: dictionary)
    }

    var isHost: Bool { lobby.isHost }
    var myId: Int? { lobby.myId }
    var code: String? { lobby.code }
    var inviteURL: URL? { lobby.code.flatMap { FriendsConfig.inviteURL(code: $0, base: lobby.baseURL) } }
    var isReconnecting: Bool {
        if case .reconnecting = lobby.state { return true }
        return false
    }
    var names: [Int: String] { Dictionary(lobby.peers.map { ($0.id, RaceRules.displayName($0.name)) }, uniquingKeysWith: { a, _ in a }) }

    var standings: [RaceRules.Row] {
        guard let board else { return [] }
        return RaceRules.standings(progress, names: names, me: lobby.myId, board: board)
    }

    var myScore: Int? { standings.first { $0.isMe }?.score }

    /// Everyone still in the room has locked a score.
    var everyoneDone: Bool {
        guard session != nil else { return false }
        return lobby.peers.allSatisfy { progress[$0.id]?.done == true }
    }

    // MARK: - Joining

    func host() async {
        failure = nil
        attach()
        if await lobby.createLobby() != nil { enterLobby() } else { fail() }
    }

    func join(code: String) async {
        failure = nil
        attach()
        if await lobby.join(code: code) { enterLobby() } else { fail() }
    }

    private func fail() {
        // `lastError` is English prose from TetherKit; the model keeps a
        // typed reason so the UI can localize it.
        failure = (lobby.lastError == "That lobby is full") ? .full : .offline
        teardownChannel()
        phase = .menu
    }

    private func enterLobby() {
        phase = .lobby
        knownPeers = Set(lobby.peers.map(\.id))
        trackLobby()
    }

    func leave() async {
        stopPlay()
        teardownChannel()
        await lobby.leave()
        progress = [:]; config = nil; board = nil; round = 0
        knownPeers = []
        phase = .menu
    }

    func backToLobby() {
        guard phase == .racing else { return }
        stopPlay()
        phase = .lobby
    }

    /// Back to the puzzle from the lobby (the clock was stopped while away).
    func resumeRace() {
        guard phase == .lobby, session != nil else { return }
        phase = .racing
        if session?.finalScore == nil { session?.setAway(false) }
        startTicker()
    }

    // MARK: - Channel

    private func attach() {
        guard channel == nil else { return }
        let ch = lobby.channel(RaceMessage.self)
        channel = ch
        inbox = Task { [weak self] in
            for await m in ch.incoming { self?.receive(from: m.from, m.message) }
        }
    }

    private func teardownChannel() {
        inbox?.cancel(); inbox = nil
        channel = nil
    }

    private func send(_ m: RaceMessage, to: Int? = nil) {
        guard let channel else { return }
        Task { try? await channel.send(m, to: to) }
    }

    // MARK: - Host actions

    /// Host picks the puzzle and everybody (including the host) starts it.
    func startRound(mode: GameMode, daily: Bool) {
        guard isHost, phase != .menu else { return }
        let cfg = RaceRules.config(round: round + 1, mode: mode, daily: daily,
                                   allowed: { WorldPackStore.shared.isUnlocked($0) })
        send(.start(cfg))
        begin(cfg)
    }

    // MARK: - Incoming

    func receive(from: Int, _ m: RaceMessage) {
        switch m {
        case .start(let cfg):
            // Only the current host decides the puzzle. A repeat of the round
            // we're already in (the late-join resend) is not a restart.
            guard from == lobby.hostId, RaceRules.validate(cfg) != nil else { return }
            if cfg.round == round, config != nil { return }
            begin(cfg)
        case .progress(let p):
            // Never let an echoed or forged message overwrite our own live state.
            guard p.round == round, board != nil, from != lobby.myId,
                  lobby.peers.contains(where: { $0.id == from }) else { return }
            progress[from] = RaceRules.clamp(p)
        case .unknown:
            break
        }
    }

    // MARK: - Round lifecycle

    private func begin(_ cfg: RaceConfig) {
        guard let v = RaceRules.validate(cfg) else { return }
        stopPlay()
        round = cfg.round
        config = cfg
        board = nil; session = nil; progress = [:]; lastSent = nil
        loading = true
        phase = .racing
        generation += 1
        let token = generation
        let dictionary = dictionary
        Task {
            let board = await Task.detached {
                Daily.freeBoard(mode: v.mode, world: v.world, seed: v.seed, dictionary: dictionary)
            }.value
            guard token == generation else { return }
            self.board = board
            self.session = GameSession(mode: v.mode, board: board, dictionary: dictionary, isDaily: false)
            self.loading = false
            self.startTicker()
        }
    }

    private func stopPlay() {
        generation += 1
        ticker?.cancel(); ticker = nil
        session?.setAway(true)
        loading = false
    }

    /// My own state as the wire carries it.
    private func current() -> RaceProgress? {
        guard let session else { return nil }
        let seconds = session.elapsedAtFinish ?? session.elapsed
        return RaceProgress(round: round, points: session.earnedPoints, words: session.found.count,
                            done: session.finalScore != nil, ms: Int(seconds * 1000))
    }

    /// Progress goes out when it changes, at most four times a second; the
    /// relay allows 40 messages a second and a Chain run can find words fast.
    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tickOnce()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    func tickOnce() {
        guard let me = lobby.myId, var p = current() else { return }
        p.ms = max(p.ms, 0)
        progress[me] = p
        quietTicks += 1
        // Unchanged state stays quiet, except a heartbeat every ~2 s that
        // refreshes the running clock for others and heals any dropped message.
        if let last = lastSent, last.points == p.points, last.done == p.done, last.words == p.words,
           quietTicks < 8 { return }
        quietTicks = 0
        lastSent = p
        send(.progress(p))
    }

    // MARK: - Lobby changes (joins, leaves, host migration)

    private func trackLobby() {
        guard phase != .menu else { return }
        withObservationTracking {
            _ = lobby.peers; _ = lobby.hostId; _ = lobby.state
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.lobbyChanged()
                self.trackLobby()
            }
        }
    }

    func lobbyChanged() {
        let ids = Set(lobby.peers.map(\.id))
        let joined = ids.subtracting(knownPeers).subtracting([lobby.myId ?? -1])
        let left = knownPeers.subtracting(ids)
        knownPeers = ids
        for id in left { progress[id] = nil }
        if lobby.state == .idle, phase != .menu { failure = .lobbyGone }
        else if lobby.state == .connected, failure == .lobbyGone { failure = nil }
        // Bring a late joiner up to date: the host resends the puzzle, and
        // everyone tells them how far along they are.
        guard let cfg = config, session != nil else { return }
        for id in joined {
            if lobby.isHost { send(.start(cfg), to: id) }
            if let mine = current() { send(.progress(mine), to: id) }
        }
    }
}
