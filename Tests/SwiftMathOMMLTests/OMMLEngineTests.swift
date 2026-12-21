import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
@testable import SwiftMathOMML

/// One row of the mapping table: a formula, its mode and the OMML it becomes.
struct MappingCase: Decodable, CustomTestStringConvertible {
    let tex: String
    let mode: String
    let omml: String
    let fidelity: String
    let tag: String?
    var testDescription: String { "\(mode): \(tex)" }
}

let mappingCases: [MappingCase] = {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = (try? Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/OMML/mapping.json"))) ?? Data("[]".utf8)
    return (try? JSONDecoder().decode([MappingCase].self, from: data)) ?? []
}()

let engine = OMMLEngine()

/// Parses an element with the namespaces of a Word document and returns the
/// qualified names of its elements and attributes, or nil when it is not
/// well-formed XML.
func parse(_ element: String) -> (elements: [String], attributes: [String])? {
    final class Collector: NSObject, XMLParserDelegate {
        var elements: [String] = []
        var attributes: [String] = []
        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName: String?, attributes attributeDict: [String: String] = [:]) {
            elements.append(qualifiedName ?? elementName)
            attributes += attributeDict.keys.filter { !$0.hasPrefix("xmlns") }
        }
    }
    let declarations = OMMLDocument.namespaces.sorted { $0.key < $1.key }
        .map { " xmlns:\($0.key)=\"\($0.value)\"" }.joined()
    let parser = XMLParser(data: Data("<w:p\(declarations)>\(element)</w:p>".utf8))
    let collector = Collector()
    parser.delegate = collector
    guard parser.parse() else { return nil }
    return (Array(collector.elements.dropFirst()), collector.attributes)
}

@Suite struct OMMLMappingTests {
    @Test func fixtureIsLoaded() { #expect(mappingCases.count > 40) }

    @Test(arguments: mappingCases)
    func mapping(_ row: MappingCase) throws {
        let document = try engine.render(row.tex, mode: row.mode == "display" ? .display : .inline)
        #expect(document.oMath == row.omml)
        #expect(document.fidelity.rawValue == row.fidelity)
        #expect(document.tag == row.tag)
        #expect(parse(document.element) != nil)
    }
}

@Suite struct OMMLEngineTests {
    @Test func displayFormulasGetTheirOwnParagraphElement() throws {
        let inline = try engine.render("x")
        #expect(inline.mode == .inline && inline.oMathPara == nil && inline.element == inline.oMath)
        let display = try engine.render("x", mode: .display)
        #expect(display.mode == .display)
        #expect(display.oMathPara == "<m:oMathPara>" + display.oMath + "</m:oMathPara>")
        #expect(display.element == display.oMathPara)
    }

    @Test func fleqnAlignsTheParagraphLeft() throws {
        var options = RenderOptions()
        options.fleqn = true
        let document = try engine.render("x", mode: .display, options: options)
        #expect(document.oMathPara?.hasPrefix(#"<m:oMathPara><m:oMathParaPr><m:jc m:val="left"/></m:oMathParaPr><m:oMath>"#) == true)
    }

    @Test func approximationsCarryDiagnosticsWithSpans() throws {
        let document = try engine.render(#"a\mathrlap{b}"#)
        #expect(document.fidelity == .approximate)
        let note = try #require(document.diagnostics.first)
        #expect(note.code == .fidelityLoss)
        #expect(note.component == .notation)
        #expect(document.diagnostics.allSatisfy { $0.featureID?.hasPrefix("omml.") == true })
        #expect(note.featureID == "omml.box.lap")
        #expect(note.spans.contains { $0.start >= 1 })
    }

    @Test func diagnosticsUseTheComponentsOf1_0() throws {
        let released: Set<String> = ["source", "notation", "resources", "layout", "drawing", "mathML", "typst"]
        let document = try engine.render(#"a\mathrlap{b}\!c"#)
        #expect(!document.diagnostics.isEmpty)
        let decoded = try JSONDecoder().decode([Diagnostic].self, from: JSONEncoder().encode(document.diagnostics))
        #expect(decoded == document.diagnostics)
        #expect(decoded.allSatisfy { released.contains($0.component.rawValue) })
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
            #expect(failure.diagnostics.contains { $0.featureID == "omml.space.negative" })
            let error: any Error = failure
            #expect((error as? any LocalizedError)?.errorDescription == "The formula has no exact OMML form")
        }
    }

    @Test func rejectedSourceFollowsThrowOnError() throws {
        #expect(throws: FormulaFailure.self) { try engine.render(#"\frac{a"#) }
        var options = RenderOptions()
        options.throwOnError = false
        let document = try engine.render(#"\frac{a"#, options: options)
        #expect(document.oMath == #"<m:oMath><m:r><m:rPr><m:nor/></m:rPr><w:rPr><w:color w:val="CC0000"/></w:rPr><m:t>\frac{a</m:t></m:r></m:oMath>"#)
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
        #expect(plain.diagnostics.contains { $0.severity == .note && $0.featureID == "omml.link" })
        let linked = try engine.render(#"\href{https://example.com}{x}"#, options: options, links: true)
        #expect(linked.linkTarget == "https://example.com")
        #expect(linked.diagnostics.isEmpty)
        #expect(linked.oMath == plain.oMath)
    }

    @Test func tagsAreReturnedNotDrawn() throws {
        let tagged = try engine.render(#"E=mc^2 \tag{3}"#, mode: .display)
        #expect(tagged.tag == "(3)")
        #expect(!tagged.oMath.contains("3"))
        let numbered = try engine.render(#"\begin{align} a &= b \\ c &= d \end{align}"#, mode: .display)
        #expect(numbered.fidelity == .approximate)
        #expect(numbered.diagnostics.contains { $0.featureID == "omml.tag.lines" })
    }

    @Test func macrosAreReturned() throws {
        let document = try engine.render(#"\gdef\R{\mathbb{R}} \R"#)
        #expect(document.macros[#"\R"#] != nil)
        #expect(document.oMath == #"<m:oMath><m:r><m:rPr><m:sty m:val="p"/></m:rPr><m:t>ℝ</m:t></m:r></m:oMath>"#)
    }

    @Test func outputIsDeterministic() throws {
        let tex = #"\sum_{i=1}^n \frac{\color{blue}{x_i}}{\sqrt[3]{y}} \begin{pmatrix} a & b \end{pmatrix}"#
        let first = try engine.render(tex, mode: .display)
        for _ in 0..<3 { #expect(try engine.render(tex, mode: .display) == first) }
    }

    @Test func operandsOfLargeOperatorsKeepTheirBrackets() throws {
        let document = try engine.render(#"\int_0^1 f(x)\,dx = 1"#)
        let body = try #require(document.oMath.components(separatedBy: "<m:e>").last?.components(separatedBy: "</m:nary>").first)
        #expect(body.contains("(") && body.contains(")"))
        #expect(document.oMath.hasSuffix("</m:nary><m:r><m:t>=1</m:t></m:r></m:oMath>"))
    }

    @Test func preScriptsAttachToTheFollowingCharacter() throws {
        #expect(try engine.render(#"{}^{14}_{6}C"#).oMath.hasPrefix("<m:oMath><m:sPre><m:sub>"))
        // Scripts on an empty base from a macro, or with nothing after them, stay scripts.
        #expect(!(try engine.render(#"\rq x"#).oMath.contains("m:sPre")))
        #expect(try engine.render(#"a{}^2"#).oMath.contains("<m:sSup><m:e/>"))
    }

    @Test func literalAmpersandsDoNotAlign() throws {
        let document = try engine.render(#"\begin{aligned} \text{R\&D} &= x \end{aligned}"#, mode: .display)
        #expect(document.oMath.contains("R＆D"))
        #expect(document.oMath.components(separatedBy: "&amp;").count == 2)
        #expect(document.diagnostics.contains { $0.featureID == "omml.ampersand" })
        #expect(try engine.render(#"a \& b"#).oMath.contains("&amp;"))
    }

    /// The output goes into a Word document as markup, so text from the
    /// formula must never become markup: every element and attribute comes
    /// from the exporter's own vocabulary.
    @Test(arguments: [
        #"\text{</m:t></m:r><w:r><w:t>x</w:t></w:r>}"#,
        #"\text{<![CDATA[ x ]]> &amp; &#x41;}"#,
        #"\operatorname{<b>}"#,
        #"\text{"'"} < > \&"#,
        #"\href{"><w:hyperlink/>}{x}"#,
        "\\text{a\u{0001}b\u{FFFE}c}",
        #"\frac{a"#,
    ])
    func sourceTextNeverBecomesMarkup(_ tex: String) throws {
        var options = RenderOptions()
        options.throwOnError = false
        options.trust = .all
        let document = try engine.render(tex, mode: .display, options: options, links: true)
        let parsed = try #require(parse(document.element), "not well-formed: \(document.element)")
        let vocabulary: Set<String> = ["m:oMathPara", "m:oMath", "m:r", "m:rPr", "m:nor", "m:sty", "m:t", "w:rPr", "w:color",
                                       "m:func", "m:funcPr", "m:fName", "m:e", "m:f", "m:num", "m:den", "m:ctrlPr", "w:b", "w:i"]
        for element in parsed.elements { #expect(vocabulary.contains(element), "\(element) in \(document.element)") }
        for attribute in parsed.attributes { #expect(["m:val", "w:val", "xml:space"].contains(attribute), "\(attribute)") }
    }

    @Test func escapesTextAndDropsCharactersXMLCannotHold() {
        #expect(OMMLXML.escape(#"a<b>&"c'"#) == "a&lt;b&gt;&amp;&quot;c'")
        #expect(OMMLXML.escape("a\u{0001}b\u{FFFE}c\u{1D400}") == "abc\u{1D400}")
        #expect(OMMLXML.run(" x", .init()) == #"<m:r><m:t xml:space="preserve"> x</m:t></m:r>"#)
    }

    @Test func unicodeInputBecomesScriptsAndText() throws {
        #expect(try engine.render("x²").oMath == (try engine.render("x^{2}").oMath))
        #expect(try engine.render("試").oMath.contains("<m:nor/>"))
    }
}
