import Foundation
import Observation
import SwiftUI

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

    /// The gallery opened on a scene.
    ///
    /// - Parameter scene: The scene to show, or `nil` for the home page.
    convenience init(scene: GalleryScene?) {
        self.init()
        if let scene { show(scene) }
    }

    /// Shows one of the scenes that the README's screenshots picture.
    ///
    /// - Parameter scene: The scene to show.
    func show(_ scene: GalleryScene) {
        compare = false
        showsInspector = false
        switch scene {
        case .home:
            selection = .home
        case .examples:
            selection = section(titled: "Environments")
        case .chemistry:
            selection = section(titled: "Reactions")
        case .compare:
            compare = true
            selection = section(titled: "Operators")
        case .playground:
            let schrödinger = Showcase.all.first { $0.title == "The Schrödinger equation" } ?? Showcase.all[0]
            openInPlayground(schrödinger.source, display: true)
            compare = true
        case .inspector:
            selection = section(titled: "Delimiters")
            if let example = selection.flatMap(examples(in:))?.first {
                inspect(example.source, display: example.mode == .display, id: example.id)
            }
        }
    }

    private func section(titled title: String) -> SidebarItem? {
        for page in catalogue.pages {
            if let index = page.sections.firstIndex(where: { $0.title == title }) {
                return .section(page: page.id, index: index)
            }
        }
        return catalogue.pages.first.map { .section(page: $0.id, index: 0) }
    }

    private func examples(in item: SidebarItem) -> [GalleryExample]? {
        guard case .section(let page, let index) = item else { return nil }
        return catalogue.examples(page: page, section: index)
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

    var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Ends the search when the reader goes to another page, which would
    /// otherwise stay hidden behind the results.
    func selectionChanged() {
        if let selection, selection != .search { search = "" }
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

/// A view of the gallery that a screenshot shows. Launch the app with
/// `-GalleryScene playground` (or `home`, `examples`, `chemistry`, `compare`, `inspector`)
/// to open it on that scene, and `-GalleryAppearance dark` (or `light`) for
/// that appearance; `Examples/SwiftMathGallery/Scripts/screenshots.sh` does
/// this for the README's screenshots. In a scene, the home page's formulas
/// hold still and render times are left out, since a simulator's times say
/// nothing about a device.
public enum GalleryScene: String, CaseIterable, Sendable {
    case home, examples, chemistry, compare, playground, inspector

    /// The scene named by the `GalleryScene` launch argument or user default.
    public static var launch: GalleryScene? {
        UserDefaults.standard.string(forKey: "GalleryScene").flatMap(GalleryScene.init(rawValue:))
    }

    /// Whether the playground and the inspector show how long a formula took.
    static var showsRenderTimes: Bool { launch == nil }

    /// The appearance named by the `GalleryAppearance` launch argument, or
    /// `nil` to follow the system.
    static var appearance: ColorScheme? {
        switch UserDefaults.standard.string(forKey: "GalleryAppearance") {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }
}
