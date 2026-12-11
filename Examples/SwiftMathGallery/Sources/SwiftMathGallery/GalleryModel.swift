import Foundation
import Observation

/// The gallery's state: what is selected, how formulas are drawn, and the
/// sources the reader has edited. Edits live only in the running app.
@MainActor @Observable final class GalleryModel {
    let catalogue: Catalogue
    let store = FormulaStore()
    private let everyExample: [GalleryExample]

    var selection: SidebarItem? = .section(page: "functions", index: 0)
    var engine: GalleryEngine = .kaTeXFonts
    /// Draws every example with all three engines side by side.
    var compare = false
    var pointSize: Double = 22
    var search = ""
    var edits: [String: String] = [:]
    var playgroundSource = #"f(x) = \int_{-\infty}^{\infty} \hat f(\xi)\,e^{2\pi i \xi x}\,d\xi"#
    var playgroundDisplay = true

    init() {
        catalogue = Catalogue.load()
        everyExample = catalogue.allExamples
    }

    func source(of example: GalleryExample) -> String { edits[example.id] ?? example.source }

    func setSource(_ source: String, of example: GalleryExample) {
        edits[example.id] = source == example.source ? nil : source
    }

    func openInPlayground(_ source: String, display: Bool) {
        playgroundSource = source
        playgroundDisplay = display
        search = ""
        selection = .playground
    }

    var searchResults: [GalleryExample] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return [] }
        return everyExample.filter { $0.source.localizedCaseInsensitiveContains(needle) }
    }

    var engines: [GalleryEngine] { compare ? GalleryEngine.allCases : [engine] }
}
