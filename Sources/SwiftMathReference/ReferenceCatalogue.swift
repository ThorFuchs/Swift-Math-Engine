import Foundation
@_exported import SwiftMathModel

/// The examples of KaTeX 0.19.1's two documentation pages, Supported Functions
/// and the Support Table, filed under their headings.
///
/// Every example is one that KaTeX accepts, taken from the engine's coverage
/// corpus by `Tools/Reference/make_catalogue.py`. Apps use it as an in-app
/// reference: the SwiftMath Gallery shows it whole, and an editor can show
/// the examples that use the command under the cursor.
///
/// ``chemistry`` is a second catalogue, written for the engine: every form of
/// `\ce` and `\pu`, with a sentence on each example.
public struct ReferenceCatalogue: Decodable, Hashable, Sendable {
    /// The KaTeX version whose documentation the examples come from.
    public let katexVersion: String
    /// The documentation pages, in the order KaTeX's site lists them.
    public let pages: [Page]

    /// A catalogue of these pages. Apps use ``katexDocumentation`` and
    /// ``chemistry``, or join their pages in a catalogue of their own; this
    /// initializer also is for previews and tests.
    ///
    /// - Parameters:
    ///   - katexVersion: The KaTeX version the examples come from.
    ///   - pages: The documentation pages, in order.
    public init(katexVersion: String, pages: [Page]) {
        self.katexVersion = katexVersion
        self.pages = pages
    }

    /// One documentation page.
    public struct Page: Decodable, Hashable, Sendable, Identifiable {
        /// A short, stable name: `functions`, `table` or `chemistry`.
        public let id: String
        /// The page's title, on katex.org for a page from there.
        public let title: String
        /// The page's Markdown file in KaTeX's repository, or for chemistry
        /// the directory of the extension that defines the commands.
        public let file: String
        /// The page's `##` sections, in order.
        public let sections: [Section]

        /// A page with these sections.
        ///
        /// - Parameters:
        ///   - id: A short, stable name, such as `functions`.
        ///   - title: The page's title.
        ///   - file: The page's Markdown file in KaTeX's repository.
        ///   - sections: The page's sections, in order.
        public init(id: String, title: String, file: String, sections: [Section]) {
            self.id = id
            self.title = title
            self.file = file
            self.sections = sections
        }

        /// The page on katex.org, or for chemistry KaTeX's mhchem extension
        /// on GitHub.
        public var webURL: URL? {
            if file.hasPrefix("contrib/") {
                return URL(string: "https://github.com/KaTeX/KaTeX/tree/main/" + file)
            }
            return URL(string: "https://katex.org/docs/" + file.replacingOccurrences(of: ".md", with: ".html"))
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
        ///
        /// - Parameters:
        ///   - title: The section's heading.
        ///   - groups: The section's groups, in order.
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
        ///
        /// - Parameters:
        ///   - title: The group's heading, or empty.
        ///   - examples: The group's examples, in order.
        public init(title: String, examples: [Example]) {
            self.title = title
            self.examples = examples
        }
    }

    /// An example as the page shows it.
    public struct Example: Decodable, Hashable, Sendable {
        /// The TeX source.
        public let source: String
        /// The style the page shows it in.
        public let mode: MathMode
        /// Its line in the page's Markdown file, or 0 for an example that
        /// comes from no file.
        public let line: Int
        /// What the example shows, in a sentence or two of Markdown with code
        /// spans. KaTeX's own pages have none.
        public let explanation: String?

        /// An example with this source.
        ///
        /// - Parameters:
        ///   - source: The TeX source.
        ///   - mode: The style the page shows it in.
        ///   - line: Its line in the page's Markdown file.
        ///   - explanation: What the example shows, in Markdown.
        public init(source: String, mode: MathMode, line: Int, explanation: String? = nil) {
            self.source = source
            self.mode = mode
            self.line = line
            self.explanation = explanation
        }

        private enum CodingKeys: String, CodingKey {
            case source, mode, line, explanation
        }

        /// An example from a catalogue's JSON, where the line and the
        /// explanation may be missing.
        ///
        /// - Parameter decoder: The decoder to read from.
        /// - Throws: A `DecodingError` when the source or the mode is missing.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            source = try container.decode(String.self, forKey: .source)
            mode = try container.decode(MathMode.self, forKey: .mode)
            line = try container.decodeIfPresent(Int.self, forKey: .line) ?? 0
            explanation = try container.decodeIfPresent(String.self, forKey: .explanation)
        }
    }

    /// The catalogue of KaTeX 0.19.1's documentation, read once from the
    /// module's resources.
    public static let katexDocumentation = load("catalogue")

    /// The notation of `\ce` and `\pu`, chemical formulas and quantities: one
    /// page of examples, each with an ``Example/explanation``. KaTeX's own
    /// documentation has only one example of each command. Read once from the
    /// module's resources.
    public static let chemistry = load("chemistry")

    private static func load(_ resource: String) -> ReferenceCatalogue {
        guard let url = Bundle.module.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalogue = try? JSONDecoder().decode(ReferenceCatalogue.self, from: data) else {
            return ReferenceCatalogue(katexVersion: "", pages: [])
        }
        return catalogue
    }

    /// The examples of one section of a page, with their identities.
    ///
    /// - Parameters:
    ///   - page: The page's ``Page/id``, such as `functions`.
    ///   - index: The section's index in the page's ``Page/sections``.
    /// - Returns: The section's examples in order, or none when there is no
    ///   such page or section.
    public func examples(page: String, section index: Int) -> [ReferenceExample] {
        guard let page = pages.first(where: { $0.id == page }), page.sections.indices.contains(index) else { return [] }
        let section = page.sections[index]
        var result: [ReferenceExample] = []
        for (g, group) in section.groups.enumerated() {
            for (e, example) in group.examples.enumerated() {
                result.append(ReferenceExample(id: "\(page.id)/\(index)/\(g)/\(e)", source: example.source,
                                               mode: example.mode, page: page.id, section: section.title,
                                               group: group.title, explanation: example.explanation))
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
    ///
    /// - Parameter name: A command with its backslash, or an environment's name.
    /// - Returns: The matching examples, or none for an empty name.
    public func examples(using name: String) -> [ReferenceExample] {
        guard !name.isEmpty else { return [] }
        return allExamples.filter { Self.source($0.source, uses: name) }
    }

    /// Whether a TeX source uses a command or an environment, with the
    /// matching rules of ``examples(using:)``.
    ///
    /// - Parameters:
    ///   - source: A TeX source.
    ///   - name: A command with its backslash, or an environment's name.
    /// - Returns: True when the source uses it.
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
    /// The style the documentation shows it in.
    public let mode: MathMode
    /// The id of its page.
    public let page: String
    /// The title of its section.
    public let section: String
    /// The title of its group, or empty.
    public let group: String
    /// What the example shows, in Markdown with code spans, or `nil`.
    public let explanation: String?

    /// An example with this identity and source. The catalogue makes these;
    /// this initializer is for previews and tests.
    ///
    /// - Parameters:
    ///   - id: A stable identity, unique in the catalogue.
    ///   - source: The TeX source.
    ///   - mode: The style the documentation shows it in.
    ///   - page: The id of its page.
    ///   - section: The title of its section.
    ///   - group: The title of its group, or empty.
    ///   - explanation: What the example shows, in Markdown.
    public init(id: String, source: String, mode: MathMode, page: String, section: String, group: String,
                explanation: String? = nil) {
        self.id = id
        self.source = source
        self.mode = mode
        self.page = page
        self.section = section
        self.group = group
        self.explanation = explanation
    }
}
