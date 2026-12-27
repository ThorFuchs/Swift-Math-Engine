import Foundation
import Testing
import SwiftMathML
import SwiftMathReference

@Suite struct ReferenceCatalogueTests {
    private let catalogue = ReferenceCatalogue.katexDocumentation

    @Test func holdsBothDocumentationPages() {
        #expect(catalogue.katexVersion == "0.19.1")
        #expect(catalogue.pages.map(\.id) == ["functions", "table"])
        #expect(catalogue.exampleCount > 1_000)
        #expect(catalogue.allExamples.count == catalogue.exampleCount)
        #expect(catalogue.pages.first?.webURL?.absoluteString == "https://katex.org/docs/supported.html")
    }

    @Test func chemistryExplainsEveryExample() throws {
        let chemistry = ReferenceCatalogue.chemistry
        #expect(chemistry.katexVersion == catalogue.katexVersion)
        #expect(chemistry.pages.map(\.id) == ["chemistry"])
        #expect(chemistry.pages.first?.webURL?.absoluteString == "https://github.com/KaTeX/KaTeX/tree/main/contrib/mhchem")
        let examples = chemistry.allExamples
        #expect(examples.count == 78)
        #expect(Set(examples.map(\.source)).count == examples.count)
        for example in examples {
            let explanation = try #require(example.explanation)
            #expect(!explanation.isEmpty && explanation.split(separator: "`", omittingEmptySubsequences: false).count % 2 == 1)
        }
        #expect(!chemistry.examples(using: #"\ce"#).isEmpty && !chemistry.examples(using: #"\pu"#).isEmpty)
        #expect(catalogue.allExamples.allSatisfy { $0.explanation == nil })
    }

    @Test func everyChemistryExampleRenders() throws {
        for example in ReferenceCatalogue.chemistry.allExamples {
            let document = try MathMLEngine().render(example.source, mode: example.mode)
            #expect(document.diagnostics.isEmpty && document.markup.contains("<math"), "\(example.source)")
        }
    }

    @Test func aJoinedCatalogueFindsBoth() {
        let joined = ReferenceCatalogue(katexVersion: catalogue.katexVersion,
                                        pages: catalogue.pages + ReferenceCatalogue.chemistry.pages)
        #expect(joined.exampleCount == catalogue.exampleCount + ReferenceCatalogue.chemistry.exampleCount)
        #expect(Set(joined.allExamples.map(\.id)).count == joined.exampleCount)
        #expect(joined.examples(using: #"\ce"#).count > 50)
    }

    @Test func examplesDecodeWithAndWithoutTheirDetails() throws {
        let full = Data(#"{"source": "x", "mode": "inline", "line": 3, "explanation": "A letter."}"#.utf8)
        #expect(try JSONDecoder().decode(ReferenceCatalogue.Example.self, from: full)
            == ReferenceCatalogue.Example(source: "x", mode: .inline, line: 3, explanation: "A letter."))
        let bare = Data(#"{"source": "y", "mode": "display"}"#.utf8)
        #expect(try JSONDecoder().decode(ReferenceCatalogue.Example.self, from: bare)
            == ReferenceCatalogue.Example(source: "y", mode: .display, line: 0))
    }

    @Test func examplesHaveStableUniqueIdentities() {
        let examples = catalogue.allExamples
        #expect(Set(examples.map(\.id)).count == examples.count)
        let first = catalogue.examples(page: "functions", section: 0)
        #expect(first.first?.id == "functions/0/0/0")
        #expect(first.first?.section == "Accents")
        #expect(catalogue.examples(page: "functions", section: 999).isEmpty)
        #expect(catalogue.examples(page: "nothing", section: 0).isEmpty)
    }

    @Test func examplesCarryTheirStyle() {
        let examples = catalogue.allExamples
        #expect(examples.contains { $0.mode == .display } && examples.contains { $0.mode == .inline })
        #expect(examples.filter { $0.source.contains(#"\begin{align"#) }.allSatisfy { $0.mode == .display })
    }

    @Test func findsCommandsAsWholeNames() {
        #expect(ReferenceCatalogue.source(#"a \to b"#, uses: #"\to"#))
        #expect(!ReferenceCatalogue.source(#"\top"#, uses: #"\to"#))
        #expect(ReferenceCatalogue.source(#"\top \to"#, uses: #"\to"#))
        #expect(ReferenceCatalogue.source(#"\frac12"#, uses: #"\frac"#))
        #expect(ReferenceCatalogue.source(#"\{ x \}"#, uses: #"\{"#))
        #expect(ReferenceCatalogue.source(#"\begin{cases} a \end{cases}"#, uses: "cases"))
        #expect(!ReferenceCatalogue.source(#"\begin{dcases} a \end{dcases}"#, uses: "cases"))
    }

    @Test func findsTheExamplesOfACommand() {
        let fractions = catalogue.examples(using: #"\frac"#)
        #expect(!fractions.isEmpty)
        #expect(fractions.allSatisfy { $0.source.contains(#"\frac"#) })
        #expect(!catalogue.examples(using: "matrix").isEmpty)
        #expect(catalogue.examples(using: "").isEmpty)
    }
}
