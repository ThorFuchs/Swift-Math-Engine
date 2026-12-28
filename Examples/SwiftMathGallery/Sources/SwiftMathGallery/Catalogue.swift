import Foundation
import SwiftMathReference

// The catalogue of KaTeX's documented examples is the engine's
// SwiftMathReference product, which MathDocs uses too.
typealias Catalogue = ReferenceCatalogue
typealias GalleryExample = ReferenceExample

extension ReferenceCatalogue {
    /// The pages of KaTeX's documentation, then the engine's own on chemistry.
    static func load() -> ReferenceCatalogue {
        let katex = ReferenceCatalogue.katexDocumentation
        return ReferenceCatalogue(katexVersion: katex.katexVersion, pages: katex.pages + ReferenceCatalogue.chemistry.pages)
    }
}

extension GalleryExample {
    /// What the example shows, with its code spans styled.
    var explanationText: AttributedString? {
        explanation.map { (try? AttributedString(markdown: $0)) ?? AttributedString($0) }
    }
}

extension Catalogue.Page {
    static let chemistryID = "chemistry"

    /// An SF Symbol for the page's tile on Home.
    var symbol: String {
        switch id {
        case "table": "tablecells"
        case Self.chemistryID: "flask"
        default: "function"
        }
    }

    /// What the page's link on the web leads to.
    var webTitle: String { id == Self.chemistryID ? "mhchem in KaTeX" : "KaTeX documentation" }
}

/// What the sidebar selects.
enum SidebarItem: Hashable, Sendable {
    case home
    case playground
    case section(page: String, index: Int)
    /// The results of a search. Only a narrow window selects them, because
    /// there the sidebar covers the detail that shows them.
    case search
}

extension Catalogue.Section {
    /// An SF Symbol for the sidebar row.
    var symbol: String {
        switch title {
        case "Accents": "character.textbox"
        case "Delimiters": "parentheses"
        case "Environments": "square.grid.3x3"
        case "HTML": "chevron.left.forwardslash.chevron.right"
        case "Letters and Unicode": "textformat.abc"
        case "Layout": "rectangle.split.2x1"
        case "Logic and Set Theory": "circle.circle"
        case "Macros": "curlybraces"
        case "Operators": "sum"
        case "Relations": "equal"
        case "Special Notation": "arrow.left.and.right.square"
        case "Style, Color, Size, and Font": "paintpalette"
        case "Symbols and Punctuation": "asterisk"
        case "Units": "ruler"
        case "Symbols": "number"
        case "Formulas": "flask"
        case "Reactions": "arrow.right"
        case "Bonds": "link"
        case "Quantities and units": "ruler"
        case "In a formula and in macros": "curlybraces"
        default: title.count <= 2 ? "character" : "function"
        }
    }
}
