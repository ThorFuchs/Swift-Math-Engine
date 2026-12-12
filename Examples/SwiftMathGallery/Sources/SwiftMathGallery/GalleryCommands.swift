import SwiftUI

extension FocusedValues {
    /// The model of the gallery window in front.
    @Entry var galleryModel: GalleryModel?
}

/// The gallery's menus: engines, comparison, formula size, and the ways to
/// the front page, the playground and the inspector, all with shortcuts.
public struct GalleryCommands: Commands {
    @FocusedValue(\.galleryModel) private var model

    public init() {}

    public var body: some Commands {
        CommandMenu("Formula") {
            Group {
                ForEach(Array(GalleryEngine.allCases.enumerated()), id: \.element) { index, engine in
                    Button(engine.title) { model?.engine = engine; model?.compare = false }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
                Button(model?.compare == true ? "Stop Comparing Engines" : "Compare Engines") { model?.compare.toggle() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Divider()
                Button("Bigger") { model?.stepSize(1) }
                    .keyboardShortcut("+", modifiers: .command)
                Button("Smaller") { model?.stepSize(-1) }
                    .keyboardShortcut("-", modifiers: .command)
            }
            .disabled(model == nil)
        }
        CommandGroup(after: .sidebar) {
            Group {
                Button("Home") { model?.search = ""; model?.selection = .home }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
                Button("Playground") { model?.search = ""; model?.selection = .playground }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Button(model?.showsInspector == true ? "Hide Inspector" : "Show Inspector") { model?.showsInspector.toggle() }
                    .keyboardShortcut("i", modifiers: [.command, .option])
            }
            .disabled(model == nil)
        }
    }
}
