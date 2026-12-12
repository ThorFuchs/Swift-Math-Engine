import Foundation

/// The examples of KaTeX's two documentation pages, filed under their headings.
/// Built by Tools/make_catalogue.py from the coverage corpus.
struct Catalogue: Decodable, Sendable {
    let katex: String
    let pages: [Page]

    struct Page: Decodable, Sendable, Identifiable {
        let id: String
        let title: String
        let file: String
        let sections: [Section]
        /// The page on katex.org.
        var webURL: URL {
            URL(string: "https://katex.org/docs/" + file.replacingOccurrences(of: ".md", with: ".html"))!
        }
    }

    struct Section: Decodable, Sendable {
        let title: String
        let groups: [Group]
        var count: Int { groups.reduce(0) { $0 + $1.examples.count } }
    }

    struct Group: Decodable, Sendable {
        let title: String
        let examples: [Example]
    }

    struct Example: Decodable, Sendable {
        let source: String
        let display: Bool
        let line: Int
    }

    static func load() -> Catalogue {
        guard let url = Bundle.module.url(forResource: "catalogue", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalogue = try? JSONDecoder().decode(Catalogue.self, from: data) else {
            return Catalogue(katex: "", pages: [])
        }
        return catalogue
    }
}

/// One example, with a stable identity for edits and list rows.
struct GalleryExample: Identifiable, Hashable, Sendable {
    let id: String
    let source: String
    let display: Bool
    let section: String
    let group: String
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

extension Catalogue {
    func examples(page: String, section index: Int) -> [GalleryExample] {
        guard let page = pages.first(where: { $0.id == page }), page.sections.indices.contains(index) else { return [] }
        let section = page.sections[index]
        var result: [GalleryExample] = []
        for (g, group) in section.groups.enumerated() {
            for (e, example) in group.examples.enumerated() {
                result.append(.init(id: "\(page.id)/\(index)/\(g)/\(e)", source: example.source, display: example.display,
                                    section: section.title, group: group.title))
            }
        }
        return result
    }

    var allExamples: [GalleryExample] {
        pages.flatMap { page in page.sections.indices.flatMap { examples(page: page.id, section: $0) } }
    }

    var exampleCount: Int { pages.reduce(0) { $0 + $1.sections.reduce(0) { $0 + $1.count } } }
}
