import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import XCTest
import SwiftMathEngine

private final class CoreXMLInspector: NSObject, XMLParserDelegate {
    let allowed: Set<String> = ["math", "semantics", "annotation", "mrow", "mi", "mn", "mo", "mspace", "mfrac", "msqrt", "mroot", "msup", "msub", "msubsup"]
    var unexpected: [String] = []
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if !allowed.contains(elementName) { unexpected.append(elementName) }
        if attributes["style"] != nil || attributes["class"] != nil { unexpected.append("presentation CSS on \(elementName)") }
    }
}

final class PublicMathMLCoreTests: XCTestCase {
    func testCoreFromRetainedCompilation() throws {
        let engine = MathEngine()
        for (source, element) in [("x+1", "<mi"), (#"\frac{x}{2}"#, "<mfrac"), (#"\sqrt{x}"#, "<msqrt"), (#"\frac{x}{\sqrt{2}}"#, "<mfrac"), (#"x^2"#, "<msup")] {
            let compiled = try engine.compile(source)
            let before = try engine.presentationMathML(compiled)
            let core = try engine.mathMLCore(compiled)
            XCTAssertTrue(core.markup.contains(element), source)
            XCTAssertTrue(core.markup.contains("<annotation encoding=\"application/x-tex\">\(source)</annotation>"), source)
            XCTAssertTrue(core.stylesheet.isEmpty, source)
            XCTAssertFalse(core.markup.contains("data-mathml-classification=\"PresentationMathML\""), source)
            let inspector = CoreXMLInspector()
            let parser = XMLParser(data: Data(core.markup.utf8)); parser.delegate = inspector
            XCTAssertTrue(parser.parse(), "\(source): \(String(describing: parser.parserError))")
            XCTAssertEqual(inspector.unexpected, [], source)
            XCTAssertEqual(before.markup, try engine.presentationMathML(compiled).markup, source)
        }
    }

    func testCallerMacroKeepsSourceAndSupportsCore() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\half#1{\frac{#1}{2}}"#, documentID: "caller")])
        let source = #"\half{x}"#
        let compiled = try engine.compile(source, options: options)
        let core = try engine.mathMLCore(compiled)
        XCTAssertTrue(core.markup.contains("<mfrac"))
        XCTAssertTrue(core.markup.contains("<annotation encoding=\"application/x-tex\">\(source)</annotation>"))
        XCTAssertFalse(core.markup.contains(#"\def\half"#))
        XCTAssertTrue(core.stylesheet.isEmpty)
    }

    func testExplicitRefusalsAndInvalidInput() throws {
        let engine = MathEngine()
        for source in [#"\mathbf{x}"#, #"\text{hello}"#, #"\genfrac{(}{)}{0pt}{1}{x}{y}"#, #"\left(x\right)"#] {
            let compiled = try engine.compile(source)
            XCTAssertThrowsError(try engine.mathMLCore(compiled), source) { error in
                guard let failure = error as? MathOutputError else { return XCTFail("Expected typed refusal") }
                XCTAssertEqual(failure.kind, .unsupported)
                XCTAssertTrue(failure.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" })
            }
            XCTAssertNoThrow(try engine.presentationMathML(compiled))
        }
        XCTAssertThrowsError(try engine.compile("x^")) { XCTAssertTrue($0 is MathCompilationError) }
    }
}
