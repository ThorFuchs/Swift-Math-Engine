import XCTest
import SwiftMathEngine
#if canImport(FoundationXML)
import FoundationXML
#endif

private final class VisibleMathText: NSObject, XMLParserDelegate {
    private var annotationDepth = 0
    private(set) var value = ""
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String:String]) {
        if name == "annotation" || annotationDepth > 0 { annotationDepth += 1 }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if annotationDepth == 0 { value += string } }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { if annotationDepth > 0 { annotationDepth -= 1 } }
}

final class TextModeMacroCompositionTests: XCTestCase {
    private func visible(_ markup: String) throws -> String {
        let reader = VisibleMathText(), parser = XMLParser(data:Data(markup.utf8))
        parser.delegate = reader; XCTAssertTrue(parser.parse())
        return reader.value
    }

    func testModeSelectionAndNestedCrossFamilyComposition() throws {
        let engine = MathEngine()
        let source = #"\text{T \TextOrMath{yes}{no} $\TextOrMath{\unknown}{\frac{1}{\sqrt{x}}}$ Z}+\overrightarrow{\frac{a}{b}}"#
        let expression = try engine.compile(source)
        XCTAssertEqual(expression.source, source)
        let markup = try engine.presentationMathML(expression).markup
        let content = try visible(markup)
        XCTAssertTrue(content.contains("yes")); XCTAssertFalse(content.contains("no"))
        XCTAssertTrue(markup.contains("<mfrac")); XCTAssertTrue(markup.contains("<msqrt"))
        XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let outputs = try engine.withLayout(expression, options:options, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
        }
    }

    func testTextDefinitionsScopeGlobalAndExpandedDefinitionMode() throws {
        let engine = MathEngine()
        let source = #"\def\A{q}\text{\def\A{z}\A{\def\A{r}\A}\A}+\A"#
        XCTAssertEqual(try visible(engine.presentationMathML(engine.compile(source)).markup).filter { !$0.isWhitespace }, "zrz+q")
        let global = #"\def\A{q}\text{\gdef\A{z}t}+\A"#
        XCTAssertEqual(try visible(engine.presentationMathML(engine.compile(global)).markup).filter { !$0.isWhitespace }, "t+z")
        let expanded = #"\text{\edef\A{\TextOrMath{ab}{cd}}\A}"#
        XCTAssertEqual(try visible(engine.presentationMathML(engine.compile(expanded)).markup), "ab")
        let skipped = #"\def\A{q}\text{\TextOrMath{yes}{\gdef\A{z}}}+\A"#
        XCTAssertEqual(try visible(engine.presentationMathML(engine.compile(skipped)).markup), "yes+q")
        let declared = #"\text{\newcommand{\A}[1]{#1!}\A{x}}"#
        XCTAssertEqual(try visible(engine.presentationMathML(engine.compile(declared)).markup), "x!")
        let renewed = #"\def\A{q}\text{\renewcommand{\A}{z}\A}+\A"#
        XCTAssertEqual(try visible(engine.presentationMathML(engine.compile(renewed)).markup), "z+q")
        let provided = #"\def\A{q}\text{\providecommand{\A}{z}\A}"#
        XCTAssertEqual(try visible(engine.presentationMathML(engine.compile(provided)).markup), "q")
        let globallyExpanded = #"\text{\xdef\A{\TextOrMath{z}{q}}}+\A"#
        XCTAssertEqual(try visible(engine.presentationMathML(engine.compile(globallyExpanded)).markup), "+z")
        XCTAssertThrowsError(try engine.compile(#"\text{\def\A{x}\A}+\A"#))
        XCTAssertNoThrow(try engine.compile("x+1"))
    }

    func testSameMacroTracksModeAcrossTextMathAndMetadata() throws {
        let engine = MathEngine()
        let source = #"\def\M#1{\TextOrMath{\textbf{#1}}{\sqrt{#1}}}\text{\M{ab} $\M{x}$}+\genfrac{\TextOrMath{(}{\sqrt{y}}}{}{0pt}{\TextOrMath{1}{0}}{a}{b}"#
        let expression = try engine.compile(source)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("data-fraction-style=\"text\""))
        XCTAssertTrue(markup.contains("<msqrt"))
        XCTAssertTrue(try visible(markup).contains("ab"))
        XCTAssertFalse(try visible(markup).contains("y"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            XCTAssertFalse(try engine.svg(expression, options:options).isEmpty)
        }
        let definedInText = #"\text{\def\F#1{\frac{#1}{2}}$\F{x}$}"#
        XCTAssertTrue(try engine.presentationMathML(engine.compile(definedInText)).markup.contains("<mfrac"))
    }

    func testModeAwareMacroInsideColoredTable() throws {
        let engine = MathEngine()
        let source = #"\def\M#1{\TextOrMath{\textit{#1}}{\frac{#1}{2}}}\textcolor{blue}{\begin{matrix}\M{x}&\sqrt{y}\\ \text{\M{ab}}&\sum_{i=1}^{n}i\end{matrix}}"#
        let expression = try engine.compile(source)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("<mtable")); XCTAssertTrue(markup.contains("<mfrac"))
        XCTAssertTrue(markup.contains("mathcolor=\"#0000ff\"")); XCTAssertTrue(try visible(markup).contains("ab"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let outputs = try engine.withLayout(expression, options:options, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
        }
    }

    func testTextChoiceShadowingArgumentBoundariesAndBudgets() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source:#"\def\TextOrMath#1#2{#2}"#, documentID:"caller.choice")])
        let expression = try engine.compile(#"\text{\TextOrMath{one}{two}}"#, options:options)
        XCTAssertEqual(try visible(engine.presentationMathML(expression).markup), "two")
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("caller.choice"))
        let first = try engine.compile(#"\text{\@firstoftwo{ab}{cd}\@secondoftwo{ef}{gh}}"#)
        XCTAssertEqual(try visible(engine.presentationMathML(first).markup), "abgh")
        let empty = try engine.compile(#"\text{A\TextOrMath{}{bad}B}"#)
        XCTAssertEqual(try visible(engine.presentationMathML(empty).markup), "AB")
        let after = try engine.compile(#"\text{\expandafter a\TextOrMath{b}{c}}"#)
        XCTAssertEqual(try visible(engine.presentationMathML(after).markup), "ab")
        XCTAssertThrowsError(try engine.compile(#"\text{\TextOrMath{a}}"#))
        var limited = MathCompileOptions(); limited.limits.expansionSteps = 8
        XCTAssertThrowsError(try engine.compile(#"\text{\def\A{\A}\A}"#, options:limited))
        XCTAssertNoThrow(try engine.compile(#"\text{ok}"#))
    }
}
