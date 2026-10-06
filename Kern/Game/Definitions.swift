import SwiftUI
import UIKit

/// A word queued for the dictionary sheet (Identifiable for `.sheet(item:)`).
struct DefinedWord: Identifiable, Equatable {
    var id: String { word }
    let word: String
}

/// Apple's on-device reference dictionary. Definitions work fully offline and
/// send nothing anywhere — the privacy mission applies to lookups too. When
/// no dictionary is downloaded, the system view offers Manage Dictionaries.
struct DefinitionSheet: UIViewControllerRepresentable {
    let word: String

    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: word)
    }

    func updateUIViewController(
        _ controller: UIReferenceLibraryViewController, context: Context
    ) {}
}

extension View {
    /// Presents the system dictionary for whatever lands in `word`.
    func definitionSheet(for word: Binding<DefinedWord?>) -> some View {
        sheet(item: word) { defined in
            DefinitionSheet(word: defined.word)
                .ignoresSafeArea()
                .accessibilityIdentifier("definition.sheet")
                .presentationDetents([.medium, .large])
        }
    }
}
