import Foundation
import Observation

/// The gallery's state: what is selected, how formulas are drawn, and the
/// sources the reader has edited. Edits live only in the running app.
@MainActor @Observable final class GalleryModel {
    let catalogue: Catalogue
    let store = FormulaStore()
    private let everyExample: [GalleryExample]

    var selection: SidebarItem? = .home
    var engine: GalleryEngine = .kaTeXFonts
    /// Draws every example with all three engines side by side.
    var compare = false
    var pointSize: Double = 22
    var search = ""
    var edits: [String: String] = [:]
    var playgroundSource = #"f(x) = \int_{-\infty}^{\infty} \hat f(\xi)\,e^{2\pi i \xi x}\,d\xi"#
    var playgroundDisplay = true
    /// The formula the inspector describes, and whether the inspector is open.
    var inspected: InspectedFormula?
    var showsInspector = false

    static let pointSizes: [Double] = [16, 22, 28, 36]

    init() {
        catalogue = Catalogue.load()
        everyExample = catalogue.allExamples
    }

    func source(of example: GalleryExample) -> String { edits[example.id] ?? example.source }

    func setSource(_ source: String, of example: GalleryExample) {
        edits[example.id] = source == example.source ? nil : source
        if inspected?.id == example.id { inspected = InspectedFormula(id: example.id, source: source, display: example.display) }
    }

    func openInPlayground(_ source: String, display: Bool) {
        playgroundSource = source
        playgroundDisplay = display
        search = ""
        selection = .playground
    }

    func inspect(_ source: String, display: Bool, id: String) {
        inspected = InspectedFormula(id: id, source: source, display: display)
        showsInspector = true
    }

    var searchResults: [GalleryExample] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return [] }
        return everyExample.filter { $0.source.localizedCaseInsensitiveContains(needle) }
    }

    var engines: [GalleryEngine] { compare ? GalleryEngine.allCases : [engine] }

    /// One step up or down the size menu.
    func stepSize(_ direction: Int) {
        guard let index = Self.pointSizes.firstIndex(of: pointSize) else { pointSize = 22; return }
        let next = min(max(index + direction, 0), Self.pointSizes.count - 1)
        pointSize = Self.pointSizes[next]
    }
}

/// A formula that the inspector describes.
struct InspectedFormula: Hashable, Sendable {
    let id: String
    let source: String
    let display: Bool
}
