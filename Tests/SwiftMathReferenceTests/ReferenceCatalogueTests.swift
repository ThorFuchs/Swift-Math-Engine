import Foundation
import Testing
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
