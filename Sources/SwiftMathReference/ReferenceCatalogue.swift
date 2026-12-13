import Foundation

/// The examples of KaTeX 0.19.1's two documentation pages, Supported Functions
/// and the Support Table, filed under their headings.
///
/// Every example is one that KaTeX accepts, taken from the engine's coverage
/// corpus by `Tools/Reference/make_catalogue.py`. Apps use it as an in-app
/// reference: the SwiftMath Gallery shows it whole, and an editor can show
/// the examples that use the command under the cursor.
public struct ReferenceCatalogue: Decodable, Hashable, Sendable {
    /// The KaTeX version whose documentation the examples come from.
    public let katex: String
    /// The documentation pages, in the order KaTeX's site lists them.
    public let pages: [Page]

    /// A catalogue of these pages.
    public init(katex: String, pages: [Page]) {
        self.katex = katex
        self.pages = pages
    }

    /// One documentation page.
    public struct Page: Decodable, Hashable, Sendable, Identifiable {
        /// A short, stable name: `functions` or `table`.
        public let id: String
        /// The page's title on katex.org.
        public let title: String
        /// The page's Markdown file in KaTeX's repository.
        public let file: String
        /// The page's `##` sections, in order.
        public let sections: [Section]

        /// A page with these sections.
        public init(id: String, title: String, file: String, sections: [Section]) {
            self.id = id
            self.title = title
            self.file = file
            self.sections = sections
        }

        /// The page on katex.org.
        public var webURL: URL? {
            URL(string: "https://katex.org/docs/" + file.replacingOccurrences(of: ".md", with: ".html"))
        }
    }

    /// A `##` section of a page, such as Accents or Delimiters.
    public struct Section: Decodable, Hashable, Sendable {
        /// The section's heading.
        public let title: String
        /// The section's `###` groups; examples before the first group are in
        /// a group with an empty title.
        public let groups: [Group]

        /// A section with these groups.
        public init(title: String, groups: [Group]) {
            self.title = title
            self.groups = groups
        }

        /// The number of examples in the section.
        public var count: Int { groups.reduce(0) { $0 + $1.examples.count } }
    }

    /// A `###` group of a section.
    public struct Group: Decodable, Hashable, Sendable {
        /// The group's heading, or empty for the examples before the first one.
        public let title: String
        /// The group's examples, in the page's order.
        public let examples: [Example]

        /// A group with these examples.
        public init(title: String, examples: [Example]) {
            self.title = title
            self.examples = examples
        }
    }

    /// An example as the page shows it.
    public struct Example: Decodable, Hashable, Sendable {
        /// The TeX source.
        public let source: String
        /// Whether the page shows it in display style.
        public let display: Bool
        /// Its line in the page's Markdown file.
        public let line: Int

        /// An example with this source.
        public init(source: String, display: Bool, line: Int) {
            self.source = source
            self.display = display
            self.line = line
        }
    }

    /// The catalogue of KaTeX 0.19.1's documentation, read once from the
    /// module's resources.
    public static let katexDocumentation: ReferenceCatalogue = {
        guard let url = Bundle.module.url(forResource: "catalogue", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalogue = try? JSONDecoder().decode(ReferenceCatalogue.self, from: data) else {
            return ReferenceCatalogue(katex: "", pages: [])
        }
        return catalogue
    }()

    /// The examples of one section of a page, with their identities; none
    /// when there is no such page or section.
    public func examples(page: String, section index: Int) -> [ReferenceExample] {
        guard let page = pages.first(where: { $0.id == page }), page.sections.indices.contains(index) else { return [] }
        let section = page.sections[index]
        var result: [ReferenceExample] = []
        for (g, group) in section.groups.enumerated() {
            for (e, example) in group.examples.enumerated() {
                result.append(ReferenceExample(id: "\(page.id)/\(index)/\(g)/\(e)", source: example.source,
                                               display: example.display, page: page.id, section: section.title,
                                               group: group.title))
            }
        }
        return result
    }

    /// Every example of every page, in order.
    public var allExamples: [ReferenceExample] {
        pages.flatMap { page in page.sections.indices.flatMap { examples(page: page.id, section: $0) } }
    }

    /// The number of examples on all pages.
    public var exampleCount: Int { pages.reduce(0) { $0 + $1.sections.reduce(0) { $0 + $1.count } } }

    /// The examples that use a command, such as `\frac`, or an environment,
    /// such as `cases`, in the pages' order.
    ///
    /// A command matches only as a whole name: `\to` does not match
    /// `\top`. A name without a backslash matches the environment of that
    /// name, as in `\begin{cases}`. Symbols such as `\{` match as written.
    public func examples(using name: String) -> [ReferenceExample] {
        guard !name.isEmpty else { return [] }
        return allExamples.filter { Self.source($0.source, uses: name) }
    }

    /// Whether a TeX source uses a command or an environment, with the
    /// matching rules of ``examples(using:)``.
    public static func source(_ source: String, uses name: String) -> Bool {
        guard name.hasPrefix("\\") else { return source.contains("\\begin{\(name)}") }
        let letters = name.dropFirst().allSatisfy(\.isLetter) && name.count > 1
        var rest = source[...]
        while let found = rest.range(of: name) {
            guard letters else { return true }
            let next = source[found.upperBound...].first
            if next.map({ !$0.isLetter }) ?? true { return true }
            rest = source[found.upperBound...]
        }
        return false
    }
}

/// One example of the catalogue, with a stable identity for lists and edits.
public struct ReferenceExample: Identifiable, Hashable, Sendable {
    /// The page's id, the section's index, the group's index and the
    /// example's index, joined by slashes.
    public let id: String
    /// The TeX source.
    public let source: String
    /// Whether the documentation shows it in display style.
    public let display: Bool
    /// The id of its page.
    public let page: String
    /// The title of its section.
    public let section: String
    /// The title of its group, or empty.
    public let group: String

    /// An example with this identity and source.
    public init(id: String, source: String, display: Bool, page: String, section: String, group: String) {
        self.id = id
        self.source = source
        self.display = display
        self.page = page
        self.section = section
        self.group = group
    }
}
