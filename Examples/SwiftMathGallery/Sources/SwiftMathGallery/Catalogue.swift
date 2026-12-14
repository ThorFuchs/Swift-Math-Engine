import Foundation
import SwiftMathReference

// The catalogue of KaTeX's documented examples is the engine's
// SwiftMathReference product, which MathDocs uses too.
typealias Catalogue = ReferenceCatalogue
typealias GalleryExample = ReferenceExample

extension ReferenceCatalogue {
    static func load() -> ReferenceCatalogue { .katexDocumentation }
}

/// What the sidebar selects.
enum SidebarItem: Hashable, Sendable {
    case home
    case playground
    case section(page: String, index: Int)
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
        default: title.count <= 2 ? "character" : "function"
        }
    }
}
