import SwiftUI
import UIKit

/// Hosts a SwiftUI view in a real (off-screen) window at a chosen size and
/// forces a full layout pass, so the view's body, geometry readers and
/// layouts all execute. Nothing here waits on time.
@MainActor
final class HostedView<Content: View> {
    let controller: UIHostingController<Content>
    let window: UIWindow

    init(_ content: Content, size: CGSize) {
        controller = UIHostingController(rootView: content)
        let frame = CGRect(origin: .zero, size: size)
        // The unit tests run inside the app, which always has a scene.
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { preconditionFailure("the test host has no window scene") }
        window = UIWindow(windowScene: scene)
        window.frame = frame
        window.rootViewController = controller
        window.isHidden = false
        controller.view.frame = frame
        layout()
    }

    func layout() {
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        window.layoutIfNeeded()
    }

    /// The size the content wants when offered `size`.
    func fitting(_ size: CGSize) -> CGSize { controller.sizeThatFits(in: size) }

    func tearDown() {
        window.isHidden = true
        window.rootViewController = nil
    }

    deinit {}
}

/// Device-shaped canvases the views must lay out on without trouble.
enum Canvas {
    static let all: [(name: String, size: CGSize, regular: Bool)] = [
        ("iPhone portrait", CGSize(width: 390, height: 844), false),
        ("iPhone landscape", CGSize(width: 844, height: 390), false),
        ("iPhone SE", CGSize(width: 320, height: 568), false),
        ("iPhone Duo unfolded", CGSize(width: 951, height: 669), true),
        ("iPad portrait", CGSize(width: 1032, height: 1376), true),
        ("iPad landscape", CGSize(width: 1376, height: 1032), true),
        ("short Mac window", CGSize(width: 900, height: 480), true),
        ("sliver", CGSize(width: 240, height: 120), false),
    ]
}
