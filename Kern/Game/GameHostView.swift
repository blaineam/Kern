import KernCore
import SwiftUI

/// Hosts today's board for a mode: generates the daily puzzle off-main, owns
/// the session, shows the first-run tutorial, and hands play to the mode view.
struct GameHostView: View {
    let mode: GameMode
    let world: World
    let dictionary: WordDictionary

    @State private var session: GameSession?
    @State private var showTutorial = false

    var body: some View {
        ZStack {
            WorldSceneView(world: world)
                .ignoresSafeArea()
            if let session {
                playView(session)
                if showTutorial {
                    TutorialOverlay(mode: mode, world: world, isPresented: $showTutorial)
                        .zIndex(1)
                }
            } else {
                ProgressView()
                    .tint(world.tileFace)
            }
        }
        .navigationTitle(Text(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task {
            guard session == nil else { return }
            let mode = mode
            let dictionary = dictionary
            let board = await Task.detached {
                Daily.board(mode: mode, dictionary: dictionary)
            }.value
            session = GameSession(mode: mode, board: board, dictionary: dictionary)
            showTutorial = Tutorial.shouldShow(mode)
            MusicEngine.shared.start(world: world)
        }
    }

    private var title: String {
        switch mode {
        case .wheel: String(localized: "Wheel")
        case .search: String(localized: "Search")
        case .chain: String(localized: "Chain")
        }
    }

    @ViewBuilder
    private func playView(_ session: GameSession) -> some View {
        switch mode {
        case .chain: ChainPlayView(session: session, world: world)
        case .wheel: WheelPlayView(session: session, world: world)
        case .search: SearchPlayView(session: session, world: world)
        }
    }
}
