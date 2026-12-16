import Foundation
import Observation

/// The gallery's state: what is selected, how formulas are drawn, and the
/// sources the reader has edited. Edits live only in the running app.
@MainActor @Observable final class GalleryModel {
    let catalogue: Catalogue
    let store = FormulaStore()
    private let everyExample: [GalleryExample]

    var selection: SidebarItem? = .home
    var font: GalleryFont = .kaTeXFonts
    /// Draws every example with all three fonts side by side.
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
    /// The playground draws formulas this much larger than the gallery.
    static let playgroundScale = 1.5

    init() {
        catalogue = Catalogue.load()
        everyExample = catalogue.allExamples
    }

    func source(of example: GalleryExample) -> String { edits[example.id] ?? example.source }

    func setSource(_ source: String, of example: GalleryExample) {
        edits[example.id] = source == example.source ? nil : source
        if inspected?.id == example.id {
            inspected = InspectedFormula(id: example.id, source: source, display: (example.mode == .display), scale: 1)
        }
    }

    func openInPlayground(_ source: String, display: Bool) {
        playgroundSource = source
        playgroundDisplay = display
        search = ""
        selection = .playground
    }

    /// Shows a formula in the inspector.
    ///
    /// - Parameter scale: The formula's size relative to ``pointSize``, so
    ///   the inspector measures it as it is drawn (the playground draws at
    ///   1.5 times the size).
    func inspect(_ source: String, display: Bool, id: String, scale: Double = 1) {
        inspected = InspectedFormula(id: id, source: source, display: display, scale: scale)
        showsInspector = true
    }

    var searchResults: [GalleryExample] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return [] }
        return everyExample.filter { $0.source.localizedCaseInsensitiveContains(needle) }
    }

    var fonts: [GalleryFont] { compare ? GalleryFont.allCases : [font] }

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
    /// The size relative to the gallery's point size.
    let scale: Double
}
