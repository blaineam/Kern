import Foundation
import KernCore
import SwiftUI
import Testing
import TetherKit
@testable import Kern

// MARK: - Fakes (no network, no timers)

/// An in-memory relay: every `open` hands back a connection that has already
/// been welcomed into a two-seat room (ids 0 and 1, host 0), records what the
/// client sends, and lets a test push frames in or drop the connection.
final class FakeRelay: Transport, @unchecked Sendable {
    final class Conn: TransportConnection, @unchecked Sendable {
        let incoming: AsyncStream<String>
        private let cont: AsyncStream<String>.Continuation
        private let lock = NSLock()
        private var _sent: [String] = []

        init() {
            var c: AsyncStream<String>.Continuation!
            incoming = AsyncStream(bufferingPolicy: .unbounded) { c = $0 }
            cont = c
        }

        var sent: [String] { lock.lock(); defer { lock.unlock() }; return _sent }
        func send(_ text: String) async throws { lock.withLock { _sent.append(text) } }
        func ping() async throws {}
        func close() { cont.finish() }
        func push(_ text: String) { cont.yield(text) }
        func drop() { cont.finish() }
    }

    private let lock = NSLock()
    private var _conns: [Conn] = []
    private var _failure: Error?
    let me: Int

    init(me: Int, failure: Error? = nil) { self.me = me; _failure = failure }

    var conns: [Conn] { lock.lock(); defer { lock.unlock() }; return _conns }
    var sentFrames: [String] { conns.flatMap(\.sent) }

    func open(_ endpoint: URL) async throws -> TransportConnection {
        if let failure = lock.withLock({ _failure }) { throw failure }
        let c = Conn()
        c.push(Self.frame(["t": "welcome", "id": me, "host": 0,
                           "peers": [["id": 0, "name": "Host"], ["id": 1, "name": "Guest"]]]))
        lock.withLock { _conns.append(c) }
        return c
    }

    static func frame(_ o: [String: Any]) -> String {
        String(data: try! JSONSerialization.data(withJSONObject: o), encoding: .utf8)!
    }
}

/// Answers `GET /api/new` for hosts named `*.kern.test` so `host()` never touches the network.
/// `ok.kern.test` returns a lobby code; any other `*.kern.test` host answers 500.
final class KernCodeStub: URLProtocol {
    static let registered: Void = { _ = URLProtocol.registerClass(KernCodeStub.self) }()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix(".kern.test") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let ok = url.host == "ok.kern.test"
        let resp = HTTPURLResponse(url: url, statusCode: ok ? 200 : 500, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        if ok { client?.urlProtocol(self, didLoad: Data(#"{"code":"WXYZ"}"#.utf8)) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// Poll (yielding, never sleeping) until `cond` holds or a generous deadline passes.
@MainActor
func settle(_ cond: @MainActor () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(30)
    while ContinuousClock.now < deadline {
        if cond() { return true }
        await Task.yield()
    }
    return cond()
}

// MARK: - RaceModel

@MainActor
struct RaceModelTests {
    private let wheelCfg = RaceConfig(round: 1, mode: "wheel", world: "ocean", seed: "5", daily: false)
    private let base = URL(string: "https://ok.kern.test")!

    private func make(me: Int, policy: ReconnectPolicy = ReconnectPolicy(), failure: Error? = nil,
                      base: URL? = nil) -> (RaceModel, FakeRelay) {
        let relay = FakeRelay(me: me, failure: failure)
        let lobby = Lobby(baseURL: base ?? self.base, displayName: "Tester", transport: relay, policy: policy)
        return (RaceModel(lobby: lobby, dictionary: Fixtures.dictionary), relay)
    }

    /// Joined and welcomed: the lobby knows its id, the roster and the host.
    private func joined(me: Int, policy: ReconnectPolicy = ReconnectPolicy()) async -> (RaceModel, FakeRelay) {
        let (model, relay) = make(me: me, policy: policy)
        await model.join(code: "abcd")
        let ok = await settle { model.lobby.myId == me && model.lobby.peers.count == 2 }
        #expect(ok)
        model.lobbyChanged()
        return (model, relay)
    }

    /// A guest (id 1) whose host (id 0) has started `wheelCfg`, with the board generated.
    private func racingGuest() async -> (RaceModel, FakeRelay) {
        let (model, relay) = await joined(me: 1)
        model.receive(from: 0, .start(wheelCfg))
        let ok = await settle { model.board != nil && model.session != nil }
        #expect(ok)
        return (model, relay)
    }

    // MARK: Joining

    @Test func joinEntersTheLobby() async {
        let (model, _) = await joined(me: 1)
        #expect(model.phase == .lobby)
        #expect(model.failure == nil)
        #expect(model.code == "ABCD")
        #expect(model.myId == 1 && !model.isHost)
        #expect(model.names == [0: "Host", 1: "Guest"])
        #expect(model.inviteURL?.absoluteString == "https://ok.kern.test/kern/?c=ABCD")
        #expect(!model.isReconnecting)
        #expect(model.standings.isEmpty && model.myScore == nil && !model.everyoneDone)
        await model.leave()
    }

    @Test func joinFailureMapsToOffline() async {
        let (model, _) = make(me: 1, failure: TetherError.closed)
        await model.join(code: "abcd")
        #expect(model.failure == .offline)
        #expect(model.phase == .menu)
    }

    @Test func joinFailureMapsToFull() async {
        let (model, _) = make(me: 1, failure: TetherError.lobbyFull)
        await model.join(code: "abcd")
        #expect(model.failure == .full)
        #expect(model.phase == .menu)
    }

    @Test func badCodeIsOffline() async {
        let (model, _) = make(me: 1)
        await model.join(code: "x")
        #expect(model.failure == .offline)
        #expect(model.phase == .menu)
    }

    @Test func aRetryClearsTheFailure() async {
        let (model, _) = make(me: 1)
        await model.join(code: "x")
        #expect(model.failure == .offline)
        await model.join(code: "abcd")
        #expect(model.failure == nil)
        #expect(model.phase == .lobby)
        await model.leave()
    }

    @Test func hostCreatesALobby() async {
        _ = KernCodeStub.registered
        let (model, _) = make(me: 0)
        await model.host()
        #expect(model.phase == .lobby)
        #expect(model.code == "WXYZ")
        #expect(model.failure == nil)
        await model.leave()
    }

    @Test func hostFailureIsOffline() async {
        _ = KernCodeStub.registered
        let (model, _) = make(me: 0, base: URL(string: "https://bad.kern.test")!)
        await model.host()
        #expect(model.failure == .offline)
        #expect(model.phase == .menu)
    }

    // MARK: Incoming messages

    @Test func aHostStartBeginsARaceAndProgressFillsTheStandings() async {
        let (model, _) = await joined(me: 1)
        model.receive(from: 0, .start(wheelCfg))
        #expect(model.phase == .racing)
        #expect(model.round == 1 && model.config == wheelCfg)
        #expect(model.loading || model.board != nil)
        let ok = await settle { model.board != nil && model.session != nil && !model.loading }
        #expect(ok)

        model.receive(from: 0, .progress(RaceProgress(round: 1, points: 5, words: 2, done: false, ms: 4000)))
        #expect(model.standings.map(\.id) == [0])
        #expect(model.standings.first?.name == "Host")
        #expect(model.standings.first?.isMe == false)
        #expect(model.myScore == nil)
        await model.leave()
    }

    @Test func startsFromGuestsBadConfigsAndOtherRoundsAreIgnored() async {
        let (model, _) = await racingGuest()
        let board = model.board
        // Not from the host.
        model.receive(from: 1, .start(RaceConfig(round: 2, mode: "chain", world: "ocean", seed: "9", daily: false)))
        #expect(model.round == 1)
        // Garbage config from the host.
        model.receive(from: 0, .start(RaceConfig(round: 2, mode: "nope", world: "ocean", seed: "9", daily: false)))
        #expect(model.round == 1)
        // Resend of the round in progress.
        model.receive(from: 0, .start(wheelCfg))
        #expect(model.round == 1 && model.board?.world == board?.world)
        // Progress for another round, and an unknown kind.
        model.receive(from: 0, .progress(RaceProgress(round: 7, points: 1, words: 1, done: false, ms: 1)))
        model.receive(from: 0, .unknown("tb-start"))
        #expect(model.standings.isEmpty)
        await model.leave()
    }

    @Test func aNewHostRoundReplacesTheBoard() async {
        let (model, _) = await racingGuest()
        model.receive(from: 0, .start(RaceConfig(round: 2, mode: "chain", world: "forest", seed: "11", daily: false)))
        #expect(model.round == 2 && model.board == nil && model.session == nil)
        let ok = await settle { model.board != nil && model.session != nil }
        #expect(ok)
        #expect(model.session?.mode == .chain)
        await model.leave()
    }

    @Test func everyoneDoneWhenAllPeersLockedAScore() async {
        let (model, _) = await racingGuest()
        model.backToLobby()   // stops the ticker so it cannot overwrite what we inject
        #expect(model.phase == .lobby)
        let par = model.board!.parPoints
        model.receive(from: 0, .progress(RaceProgress(round: 1, points: par, words: 6, done: true, ms: 30_000)))
        #expect(!model.everyoneDone)
        model.receive(from: 1, .progress(RaceProgress(round: 1, points: par, words: 6, done: true, ms: 50_000)))
        #expect(model.everyoneDone)
        #expect(model.standings.map(\.rank) == [1, 2])
        #expect(model.standings.map(\.id) == [0, 1])
        #expect((model.myScore ?? 0) > 0)
        await model.leave()
    }

    // MARK: Ticking

    @Test func tickOnceRecordsMyProgressAndSendsIt() async {
        let (model, relay) = await racingGuest()
        model.backToLobby()
        model.tickOnce()
        #expect(model.standings.contains { $0.isMe })
        for _ in 0..<10 { model.tickOnce() }   // quiet ticks, then a heartbeat
        let sent = await settle { relay.sentFrames.contains { $0.contains("kn-prog") } }
        #expect(sent)
        await model.leave()
    }

    @Test func tickOnceDoesNothingBeforeThereIsASession() async {
        let (model, _) = await joined(me: 1)
        model.tickOnce()
        #expect(model.standings.isEmpty)
        await model.leave()
    }

    // MARK: Host actions

    @Test func hostStartRoundBroadcastsAndBegins() async {
        let (model, relay) = await joined(me: 0)
        #expect(model.isHost)
        model.startRound(mode: .wheel, daily: false)
        #expect(model.phase == .racing && model.round == 1)
        #expect(model.config?.mode == "wheel" && model.config?.daily == false)
        let sent = await settle { relay.sentFrames.contains { $0.contains("kn-start") } }
        #expect(sent)
        let ok = await settle { model.session != nil }
        #expect(ok)

        model.startRound(mode: .chain, daily: true)
        #expect(model.round == 2 && model.config?.daily == true && model.config?.mode == "chain")
        let ok2 = await settle { model.session?.mode == .chain }
        #expect(ok2)
        await model.leave()
    }

    @Test func guestsAndTheMenuCannotStartARound() async {
        let (guest, _) = await joined(me: 1)
        guest.startRound(mode: .wheel, daily: false)
        #expect(guest.phase == .lobby && guest.config == nil)
        await guest.leave()

        let (menu, _) = make(me: 0)
        menu.startRound(mode: .wheel, daily: false)
        #expect(menu.phase == .menu)
    }

    // MARK: Lobby <-> race

    @Test func backToLobbyAndResume() async {
        let (model, _) = await racingGuest()
        model.backToLobby()
        #expect(model.phase == .lobby && model.session != nil)
        model.backToLobby()   // already in the lobby: no-op
        #expect(model.phase == .lobby)
        model.resumeRace()
        #expect(model.phase == .racing)
        await model.leave()
    }

    @Test func backToLobbyAndResumeAreGuarded() async {
        let (model, _) = await joined(me: 1)
        model.backToLobby()          // not racing
        #expect(model.phase == .lobby)
        model.resumeRace()           // no session yet
        #expect(model.phase == .lobby)
        await model.leave()

        let (idle, _) = make(me: 1)
        idle.backToLobby()
        idle.resumeRace()
        #expect(idle.phase == .menu)
    }

    @Test func leaveResetsEverything() async {
        let (model, _) = await racingGuest()
        model.receive(from: 0, .progress(RaceProgress(round: 1, points: 3, words: 1, done: false, ms: 10)))
        await model.leave()
        #expect(model.phase == .menu)
        #expect(model.round == 0 && model.config == nil && model.board == nil)
        #expect(model.standings.isEmpty)
        #expect(model.code == nil)
    }

    // MARK: Lobby changes

    @Test func aLateJoinerGetsThePuzzleAndProgressFromTheHost() async {
        let (model, relay) = await joined(me: 0)
        model.startRound(mode: .wheel, daily: false)
        let ok = await settle { model.session != nil }
        #expect(ok)

        relay.conns.last!.push(FakeRelay.frame(["t": "join", "peer": ["id": 2, "name": "Newcomer"]]))
        let seated = await settle { model.lobby.peers.count == 3 }
        #expect(seated)
        model.lobbyChanged()
        let resent = await settle {
            relay.sentFrames.contains { $0.contains("kn-start") && $0.contains("\"to\":2") }
        }
        #expect(resent)
        let told = await settle {
            relay.sentFrames.contains { $0.contains("kn-prog") && $0.contains("\"to\":2") }
        }
        #expect(told)
        await model.leave()
    }

    @Test func aLeaversProgressIsDropped() async {
        let (model, relay) = await racingGuest()
        model.backToLobby()
        model.receive(from: 0, .progress(RaceProgress(round: 1, points: 4, words: 2, done: false, ms: 900)))
        #expect(model.standings.map(\.id) == [0])
        relay.conns.last!.push(FakeRelay.frame(["t": "leave", "id": 0, "host": 1]))
        let gone = await settle { model.lobby.peers.count == 1 }
        #expect(gone)
        model.lobbyChanged()
        #expect(model.standings.isEmpty)
        #expect(model.isHost, "host migrates to the remaining guest")
        await model.leave()
    }

    @Test func losingTheConnectionFlagsLobbyGone() async {
        var policy = ReconnectPolicy()
        policy.maxAttempts = 0   // give up at once instead of timing a retry
        let (model, relay) = await joined(me: 1, policy: policy)
        relay.conns.last!.drop()
        let idle = await settle { model.lobby.state == .idle }
        #expect(idle)
        model.lobbyChanged()
        #expect(model.failure == .lobbyGone)
        await model.leave()
    }

    // MARK: Views

    private func render<V: View>(_ view: V) {
        for size in [CGSize(width: 390, height: 844), CGSize(width: 1376, height: 1032)] {
            let hosted = HostedView(view, size: size)
            let fit = hosted.fitting(size)
            #expect(fit.width.isFinite && fit.height.isFinite)
            hosted.tearDown()
        }
    }

    private func friends(_ model: RaceModel) -> some View {
        NavigationStack { FriendsView(world: WorldCatalog.ocean, dictionary: Fixtures.dictionary, model: model) }
    }

    @Test func friendsMenuRenders() {
        let (model, _) = make(me: 1)
        render(friends(model))
    }

    @Test func friendsMenuRendersEveryFailureBanner() async {
        for failure in [TetherError.closed, .lobbyFull] {
            let (model, _) = make(me: 1, failure: failure)
            await model.join(code: "abcd")
            render(friends(model))
        }
        let (gone, _) = await joined(me: 1)
        render(friends(gone))
        await gone.leave()
    }

    @Test func friendsLobbyRendersForGuestAndHost() async {
        let (guest, _) = await joined(me: 1)
        render(friends(guest))
        await guest.leave()

        let (host, _) = await joined(me: 0)
        render(friends(host))
        await host.leave()
    }

    @Test func friendsLobbyWithARaceInProgressOffersResume() async {
        let (model, _) = await racingGuest()
        model.backToLobby()
        render(friends(model))
        await model.leave()
    }

    @Test func friendsLobbyShowsLobbyGoneBanner() async {
        var policy = ReconnectPolicy()
        policy.maxAttempts = 0
        let (model, relay) = await joined(me: 0, policy: policy)
        relay.conns.last!.drop()
        _ = await settle { model.lobby.state == .idle }
        model.lobbyChanged()
        render(friends(model))
        await model.leave()
    }

    @Test func friendsRaceRendersLoadingAndEveryMode() async {
        // Loading: the round has started but the board is still being built.
        let (loading, _) = await joined(me: 1)
        loading.receive(from: 0, .start(wheelCfg))
        render(friends(loading))
        _ = await settle { loading.session != nil }
        await loading.leave()

        for mode in ["wheel", "chain", "search"] {
            let (model, _) = await joined(me: 1)
            model.receive(from: 0, .start(RaceConfig(round: 1, mode: mode, world: "ocean", seed: "5", daily: false)))
            let ok = await settle { model.session != nil }
            #expect(ok, "\(mode)")
            model.receive(from: 0, .progress(RaceProgress(round: 1, points: 3, words: 1, done: false, ms: 500)))
            render(friends(model))
            await model.leave()
        }

        // A host racing gets the "next puzzle" continuation.
        let (host, _) = await joined(me: 0)
        host.startRound(mode: .wheel, daily: false)
        _ = await settle { host.session != nil }
        render(friends(host))
        await host.leave()
    }

    @Test func raceBarAndStandingsRenderEveryRowKind() async {
        let (model, _) = await racingGuest()
        model.backToLobby()
        let par = model.board!.parPoints
        model.receive(from: 0, .progress(RaceProgress(round: 1, points: par, words: 6, done: true, ms: 30_000)))
        model.receive(from: 1, .progress(RaceProgress(round: 1, points: 2, words: 1, done: false, ms: 9_000)))
        #expect(model.standings.count == 2)
        for world in [WorldCatalog.ocean, WorldCatalog.ocean.friendsTinted()] {
            render(RaceBar(model: model, world: world))
            render(RaceStandingsList(model: model, world: world))
        }
        await model.leave()
    }

    @Test func raceStandingsAreEmptyWithoutABoard() {
        let (model, _) = make(me: 1)
        render(RaceBar(model: model, world: WorldCatalog.ocean))
        render(RaceStandingsList(model: model, world: WorldCatalog.ocean))
    }
}
