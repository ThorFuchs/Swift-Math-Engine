import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
@testable import SwiftMathODF

/// One row of the mapping table: a formula, its mode, the MathML presentation
/// and the StarMath text it becomes. The StarMath column was read back with
/// LibreOffice 24.2 when it was recorded.
struct MappingCase: Decodable, CustomTestStringConvertible {
    let tex: String
    let mode: String
    let mathML: String
    let starMath: String
    let fidelity: String
    let tag: String?
    var testDescription: String { "\(mode): \(tex)" }
}

let mappingCases: [MappingCase] = {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = (try? Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/ODF/mapping.json"))) ?? Data("[]".utf8)
    return (try? JSONDecoder().decode([MappingCase].self, from: data)) ?? []
}()

let engine = ODFEngine()

/// Parses a `math` element and returns the names of its elements, its
/// attributes and the namespace of the root, or nil when it is not
/// well-formed XML.
func parse(_ math: String) -> (elements: [String], attributes: [String], namespace: String?)? {
    final class Collector: NSObject, XMLParserDelegate {
        var elements: [String] = []
        var attributes: [String] = []
        var namespace: String?
        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName: String?, attributes attributeDict: [String: String] = [:]) {
            if elements.isEmpty { namespace = namespaceURI }
            elements.append(qualifiedName ?? elementName)
            attributes += attributeDict.keys.filter { !$0.hasPrefix("xmlns") }.map { (qualifiedName ?? elementName) + "@" + $0 }
        }
    }
    let parser = XMLParser(data: Data(math.utf8))
    parser.shouldProcessNamespaces = true
    let collector = Collector()
    parser.delegate = collector
    guard parser.parse() else { return nil }
    return (collector.elements, collector.attributes, collector.namespace)
}

@Suite struct ODFMappingTests {
    @Test func fixtureIsLoaded() { #expect(mappingCases.count > 40) }

    @Test(arguments: mappingCases)
    func mapping(_ row: MappingCase) throws {
        let document = try engine.render(row.tex, mode: row.mode == "display" ? .display : .inline)
        #expect(document.mathML == row.mathML)
        #expect(document.starMath == row.starMath)
        #expect(document.fidelity.rawValue == row.fidelity)
        #expect(document.tag == row.tag)
        #expect(parse(document.math) != nil)
    }
}

@Suite struct ODFEngineTests {
    @Test func mathHoldsPresentationStarMathAndTeX() throws {
        let document = try engine.render(#"\frac{a}{b}"#)
        #expect(document.math == #"<math xmlns="http://www.w3.org/1998/Math/MathML"><semantics>"#
            + #"<mfrac><mi>a</mi><mi>b</mi></mfrac>"#
            + #"<annotation encoding="StarMath 5.0">{{a} over {b}}</annotation>"#
            + #"<annotation encoding="application/x-tex">\frac{a}{b}</annotation></semantics></math>"#)
        #expect(document.contentXML == "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + document.math + "\n")
        #expect(ODFDocument.mediaType == "application/vnd.oasis.opendocument.formula")
        #expect(ODFDocument.namespace == "http://www.w3.org/1998/Math/MathML")
    }

    @Test func displayFormulasAreBlocks() throws {
        #expect(!(try engine.render("x").math.contains("display=")))
        let display = try engine.render("x", mode: .display)
        #expect(display.mode == .display)
        #expect(display.math.hasPrefix(#"<math xmlns="http://www.w3.org/1998/Math/MathML" display="block">"#))
    }

    @Test func emptyFormulasKeepOnePresentationElement() throws {
        let document = try engine.render(#"\relax"#)
        #expect(document.mathML == "<mrow/>")
        #expect(document.starMath.isEmpty)
        #expect(parse(document.math) != nil)
    }

    @Test func approximationsCarryDiagnosticsWithSpans() throws {
        let document = try engine.render(#"a\mathrlap{b}"#)
        #expect(document.fidelity == .approximate)
        let note = try #require(document.diagnostics.first)
        #expect(note.code == .fidelityLoss)
        #expect(note.component == .notation)
        #expect(document.diagnostics.allSatisfy { $0.featureID?.hasPrefix("odf.") == true })
        #expect(note.featureID == "odf.box.lap")
        #expect(note.spans.contains { $0.start >= 1 })
    }

    @Test func strictPolicyRejectsApproximations() throws {
        #expect(throws: FormulaFailure.self) { try engine.render(#"a\!b"#, policy: .strict) }
        #expect(try engine.render(#"\frac ab"#, policy: .strict).fidelity == .exact)
    }

    @Test func failureReadsAsItsMessage() throws {
        do {
            _ = try engine.render(#"a\!b"#, policy: .strict)
            Issue.record("strict policy accepted an approximation")
        } catch let failure as FormulaFailure {
            #expect(failure.stage == .export)
            #expect(failure.diagnostics.contains { $0.featureID == "odf.space.negative" })
            let error: any Error = failure
            #expect((error as? any LocalizedError)?.errorDescription == "The formula has no exact ODF form")
        }
    }

    @Test func rejectedSourceFollowsThrowOnError() throws {
        #expect(throws: FormulaFailure.self) { try engine.render(#"\frac{a"#) }
        var options = RenderOptions()
        options.throwOnError = false
        let document = try engine.render(#"\frac{a"#, options: options)
        #expect(document.mathML == ##"<mstyle mathcolor="#CC0000"><mtext>\frac{a</mtext></mstyle>"##)
        #expect(document.starMath == #"{color rgb 204 0 0 {"\frac{a"}}"#)
        #expect(document.fidelity == .approximate)
        #expect(throws: FormulaFailure.self) { try engine.render(#"\frac{a"#, options: options, policy: .strict) }
    }

    @Test func invalidRequestsFail() {
        var budgets = EngineBudgets()
        budgets.sourceBytes = 0
        #expect(throws: FormulaFailure.self) { try engine.render("x", budgets: budgets) }
    }

    @Test func linksAreContentUnlessAsked() throws {
        var options = RenderOptions()
        options.trust = .all
        let plain = try engine.render(#"\href{https://example.com}{x}"#, options: options)
        #expect(plain.linkTarget == nil)
        #expect(plain.fidelity == .exact)
        #expect(plain.diagnostics.contains { $0.severity == .note && $0.featureID == "odf.link" })
        let linked = try engine.render(#"\href{https://example.com}{x}"#, options: options, links: true)
        #expect(linked.linkTarget == "https://example.com")
        #expect(linked.diagnostics.isEmpty)
        #expect(linked.math == plain.math)
    }

    @Test func tagsAreReturnedNotDrawn() throws {
        let tagged = try engine.render(#"E=mc^2 \tag{3}"#, mode: .display)
        #expect(tagged.tag == "(3)")
        #expect(!tagged.mathML.contains("3") && !tagged.starMath.contains("3"))
        let numbered = try engine.render(#"\begin{align} a &= b \\ c &= d \end{align}"#, mode: .display)
        #expect(numbered.fidelity == .approximate)
        #expect(numbered.diagnostics.contains { $0.featureID == "odf.tag.lines" })
    }

    @Test func macrosAreReturned() throws {
        let document = try engine.render(#"\gdef\R{\mathbb{R}} \R"#)
        #expect(document.macros[#"\R"#] != nil)
        #expect(document.mathML == "<mi>ℝ</mi>")
    }

    @Test func outputIsDeterministic() throws {
        let tex = #"\sum_{i=1}^n \frac{\color{blue}{x_i}}{\sqrt[3]{y}} \begin{pmatrix} a & b \end{pmatrix}"#
        let first = try engine.render(tex, mode: .display)
        for _ in 0..<3 { #expect(try engine.render(tex, mode: .display) == first) }
    }

    /// LibreOffice reads `color hex 9E034E` as the number 9E034 and an E.
    @Test func colorsAreWrittenAsRGB() throws {
        let document = try engine.render(##"\color{#9E034E}{x}"##)
        #expect(document.starMath == "{color rgb 158 3 78 {x}}")
        #expect(document.mathML == ##"<mstyle mathcolor="#9E034E"><mi>x</mi></mstyle>"##)
    }

    @Test func functionNamesAreNamesEvenWhenTheySpellKeywords() throws {
        #expect(try engine.render(#"\sin x"#).starMath == "{{func sin} x}")
        #expect(try engine.render(#"\operatorname{over} x"#).starMath == "{{func over} x}")
        #expect(try engine.render(#"\lim_{n} a"#, mode: .display).starMath == "{{func lim csub {n}} a}")
    }

    /// Letters are separate identifiers, so a run of them never spells a keyword.
    @Test func lettersNeverSpellKeywords() throws {
        #expect(try engine.render("over").starMath == "o v e r")
        #expect(try engine.render(#"\mathrm{over}"#).starMath == "nitalic o nitalic v nitalic e nitalic r")
        #expect(try engine.render(#"\text{over}"#).starMath == #""over""#)
    }

    /// StarMath reads its reserved characters as commands, so they are escaped or quoted.
    @Test func reservedCharactersStayCharacters() throws {
        #expect(try engine.render(#"\{ x \}"#).starMath == #"\{ x \}"#)
        #expect(try engine.render(##"a \# b \% c"##).starMath == ##"a "#" b "%" c"##)
        #expect(try engine.render(#"\text{a"b}"#).starMath == #""a\"b""#)
        // A backslash before the closing quote would escape it; a word joiner keeps it apart.
        #expect(try engine.render(#"\text{\textbackslash}"#).starMath == "\"\\\u{2060}\"")
        // A combining mark does not make a reserved character plain.
        #expect(try engine.render(#"\not[x"#).starMath.hasPrefix("\"[\u{0338}\""))
    }

    /// The output goes into an ODF document as markup, so text from the
    /// formula must never become markup: every element and attribute comes
    /// from the exporter's own vocabulary, and the StarMath and TeX reach the
    /// annotations only as escaped text.
    @Test(arguments: [
        #"\text{</mtext></semantics></math><office:text>x</office:text>}"#,
        #"\text{<![CDATA[ x ]]> &amp; &#x41;}"#,
        #"\operatorname{<b>}"#,
        #"\text{"'"} < > \&"#,
        #"\href{"><draw:a/>}{x}"#,
        "\\text{a\u{0001}b\u{FFFE}c}",
        #"\frac{a"#,
        #"\text{%% comment} x"#,
    ])
    func sourceTextNeverBecomesMarkup(_ tex: String) throws {
        var options = RenderOptions()
        options.throwOnError = false
        options.trust = .all
        let document = try engine.render(tex, mode: .display, options: options, links: true)
        let parsed = try #require(parse(document.math), "not well-formed: \(document.math)")
        #expect(parsed.namespace == ODFDocument.namespace)
        let vocabulary: Set<String> = ["math", "semantics", "annotation", "mrow", "mi", "mn", "mo", "mtext", "mstyle",
                                       "msub", "msup", "msubsup", "munder", "mover", "mfrac", "mspace"]
        for element in parsed.elements { #expect(vocabulary.contains(element), "\(element) in \(document.math)") }
        let attributes: Set<String> = ["math@display", "annotation@encoding", "mi@mathvariant", "mtext@mathvariant",
                                       "mo@stretchy", "mo@separator", "mo@fence", "mstyle@mathcolor", "mspace@width"]
        for attribute in parsed.attributes { #expect(attributes.contains(attribute), "\(attribute)") }
        #expect(parsed.elements.filter { $0 == "annotation" }.count == 2)
        #expect(parsed.elements.filter { $0 == "math" }.count == 1)
    }

    @Test func escapesTextAndDropsCharactersXMLCannotHold() {
        #expect(ODFXML.escape(#"a<b>&"c'"#) == "a&lt;b&gt;&amp;&quot;c'")
        #expect(ODFXML.escape("a\u{0001}b\u{FFFE}c\u{1D400}") == "abc\u{1D400}")
        #expect(ODFXML.number(0.16666) == "0.1667")
        #expect(ODFXML.number(2) == "2")
    }

    @Test func unicodeInputBecomesScriptsAndText() throws {
        #expect(try engine.render("x²").math.replacingOccurrences(of: "x²", with: "x^{2}")
            == (try engine.render("x^{2}").math))
        #expect(try engine.render("試").mathML.contains("試"))
    }
}
