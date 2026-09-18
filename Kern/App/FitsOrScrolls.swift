import SwiftUI

/// Keeps its content centred while the window has room for it, and hands the
/// overflow to a scroll view when it doesn't.
///
/// On the Mac, Kern is an iPad app in a window the player can drag to any
/// shape — including short, wide shapes no iPad has. A card laid out for a
/// tall screen simply lost its lower half there: the buttons were off the
/// bottom edge with no way to reach them, which is the difference between an
/// awkward layout and a stuck game. Nothing about the roomy case changes;
/// `minHeight` fills the window exactly as before when the content fits.
struct FitsOrScrolls<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical) {
                content
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: proxy.size.height, alignment: .center)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
