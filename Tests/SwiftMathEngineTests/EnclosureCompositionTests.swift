import XCTest
import SwiftMathEngine
#if canImport(FoundationXML)
import FoundationXML
#endif

private final class EnclosurePaintObserver: NSObject, XMLParserDelegate {
    private var stack: [String?] = []
    private(set) var marks: [String?] = []
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let color = attributes["fill"] ?? stack.last ?? nil
        stack.append(color)
        if name == "path", attributes["data-glyph"] == nil { marks.append(color) }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { _ = stack.popLast() }
}

final class EnclosureCompositionTests: XCTestCase {
    func testCancellationFamilyAndSharedExports() throws {
        let engine = MathEngine()
        let cases: [(String, String)] = [
            (#"\cancel{x}"#, "updiagonalstrike"),
            (#"\bcancel{\frac{x}{y}}"#, "downdiagonalstrike"),
            (#"\xcancel{\sqrt{x}+\begin{matrix}a&b\\c&d\end{matrix}}"#, "updiagonalstrike downdiagonalstrike"),
            (#"\sout{x+y}"#, "horizontalstrike"),
            (#"\phase{\frac{x}{\sqrt{y}}}"#, "phasorangle"),
            (#"\angl{a $x^2$}"#, "actuarial"),
            (#"x^{\phase{a}}"#, "phasorangle"),
            (#"\text{a \sout{hello $x^2$} z}"#, "horizontalstrike")
        ]
        for (source, notation) in cases {
            let expression = try engine.compile(source)
            XCTAssertEqual(expression.source, source)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("notation=\"" + notation + "\""), source)
            XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
                XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
            }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let output = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(output.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                XCTAssertTrue(String(decoding: output[0].data, as: UTF8.self).contains("<path"), source)
            }
        }
    }

    func testTextStrikeoutInheritsScopedForeground() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\text{A \textcolor{red}{\sout{old}} B}"#)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("mathcolor=\"#ff0000\""))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            options.foreground = MathColor(red: 0, green: 0, blue: 1)
            let observer = EnclosurePaintObserver()
            let parser = XMLParser(data: Data(try engine.svg(expression, options: options).utf8))
            parser.delegate = observer; XCTAssertTrue(parser.parse())
            XCTAssertEqual(observer.marks.filter { $0 == "rgb(100.0%,0%,0%)" }.count, 1)
        }
    }

    func testCancellationPreservesFollowingGlyphPlacement() throws {
        let engine = MathEngine()
        let plain = try engine.compile("x+y")
        let marked = try engine.compile(#"\cancel{x}+y"#)
        let regex = try NSRegularExpression(pattern: #"data-glyph="[^"]+" transform="translate\(([-+0-9.eE]+) ([-+0-9.eE]+)\)"#)
        func positions(_ svg: String) throws -> [(Double, Double)] {
            let text = svg as NSString
            return try regex.matches(in: svg, range: NSRange(location: 0, length: text.length)).map { match in
                (try XCTUnwrap(Double(text.substring(with: match.range(at: 1)))), try XCTUnwrap(Double(text.substring(with: match.range(at: 2)))))
            }
        }
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let a = try positions(engine.svg(plain, options: options))
            let b = try positions(engine.svg(marked, options: options))
            XCTAssertEqual(a.count, 3); XCTAssertEqual(b.count, 3)
            if a.count == 3 && b.count == 3 {
                XCTAssertEqual(a[2].0 - a[0].0, b[2].0 - b[0].0, accuracy: 1e-9)
                XCTAssertEqual(a[2].1 - a[0].1, b[2].1 - b[0].1, accuracy: 1e-9)
            }
            // Enclosures are ordinary atoms even when their content is binary.
            let ordinary = try positions(engine.svg(engine.compile("a{+}b"), options: options))
            let cancelled = try positions(engine.svg(engine.compile(#"a\cancel{+}b"#), options: options))
            XCTAssertEqual(ordinary.count, 3); XCTAssertEqual(cancelled.count, 3)
            if ordinary.count == 3 && cancelled.count == 3 {
                XCTAssertEqual(ordinary[2].0 - ordinary[0].0, cancelled[2].0 - cancelled[0].0, accuracy: 1e-9)
            }
        }
        var display = MathCompileOptions(); display.mode = .display
        let expression = try engine.compile(#"\xcancel{\frac{a}{b}}"#, options: display)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            XCTAssertFalse(try engine.svg(expression, options: options).isEmpty)
        }
    }

    func testMacroColorScopesAndRecovery() throws {
        let engine = MathEngine()
        var compile = MathCompileOptions()
        compile.macroSet = MathMacroSet([.init(source: #"\def\D#1{\xcancel{#1}}"#, documentID: "caller.cancel")])
        let expression = try engine.compile(#"\textcolor{red}{\D{\frac{x}{2}}}+y"#, options: compile)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("caller.cancel")); XCTAssertTrue(markup.contains("mathcolor=\"#ff0000\""))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            options.foreground = MathColor(red: 0, green: 0, blue: 1)
            let svg = try engine.svg(expression, options: options)
            let observer = EnclosurePaintObserver(), parser = XMLParser(data: Data(svg.utf8))
            parser.delegate = observer; XCTAssertTrue(parser.parse())
            XCTAssertGreaterThanOrEqual(observer.marks.filter { $0 == "rgb(100.0%,0%,0%)" }.count, 2)
        }
        for source in [#"\cancel{"#, #"\bcancel"#, #"\text{\cancel{x}}"#] { XCTAssertThrowsError(try engine.compile(source), source) }
        var limited = MathCompileOptions(); limited.limits.expansionSteps = 8
        XCTAssertThrowsError(try engine.compile(#"\def\C{\cancel{\C}}\C"#, options: limited))
        var drawing = MathCompileOptions(); drawing.limits.drawOperations = 2
        XCTAssertThrowsError(try engine.svg(engine.compile(#"\xcancel{x+y}"#, options: drawing)))
        XCTAssertNoThrow(try engine.compile(#"\cancel{x}"#))
        let unbraced = try engine.compile(#"\cancel\frac12+x"#)
        let unbracedMarkup = try engine.presentationMathML(unbraced).markup
        XCTAssertTrue(unbracedMarkup.contains("<mfrac")); XCTAssertTrue(unbracedMarkup.contains(">+</mo>"))
        XCTAssertThrowsError(try engine.compile(#"\cancel\sqrt{x}"#))
        let shadowed = try engine.compile(#"\def\cancel#1{#1}\cancel{x}"#)
        XCTAssertFalse(try engine.presentationMathML(shadowed).markup.contains("updiagonalstrike"))
    }
    func testPhaseMacroPaintAndMalformedRecovery() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source:#"\def\phasor#1{\phase{#1}}"#, documentID:"phase.definition")])
        let source = #"\textcolor{red}{\phasor{\sqrt{x}+1}}+y"#
        let expression = try engine.compile(source, options:options)
        XCTAssertEqual(expression.source, source)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("phasorangle")); XCTAssertTrue(markup.contains("phase.definition"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let svg = try engine.svg(expression, options:layout)
            let observer = EnclosurePaintObserver(), parser = XMLParser(data:Data(svg.utf8))
            parser.delegate = observer; XCTAssertTrue(parser.parse())
            XCTAssertTrue(observer.marks.contains("rgb(100.0%,0%,0%)"))
        }
        XCTAssertThrowsError(try engine.compile(#"\phase{"#))
        XCTAssertNoThrow(try engine.compile(#"\phase{x}"#))
    }

    func testActuarialAnglePreservesMacroAndTextScope() throws {
        let engine = MathEngine()
        var compile = MathCompileOptions()
        compile.macroSet = MathMacroSet([.init(source:#"\def\A#1{\angl{#1}}"#, documentID:"angle.definition")])
        let source = #"\textcolor{red}{\A{rate $x^2$}}+y"#
        let expression = try engine.compile(source, options:compile)
        XCTAssertEqual(expression.source, source)
        let mathML = try engine.presentationMathML(expression).markup
        XCTAssertTrue(mathML.contains("actuarial")); XCTAssertTrue(mathML.contains("angle.definition"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let outputs = try engine.withLayout(expression, options:options, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
            XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            let observer = EnclosurePaintObserver(), parser = XMLParser(data:outputs[0].data)
            parser.delegate = observer; XCTAssertTrue(parser.parse())
            XCTAssertGreaterThanOrEqual(observer.marks.filter { $0 == "rgb(100.0%,0%,0%)" }.count, 1)
        }
        XCTAssertThrowsError(try engine.compile(#"\angl{"#))
        XCTAssertThrowsError(try engine.compile(#"\text{\angl{x}}"#))
        XCTAssertNoThrow(try engine.compile(#"\angl{x}+y"#))
    }

    func testOptionalMathModeStrikeoutWarning() throws {
        let engine = MathEngine()
        let defaultValue = try engine.compile(#"\sout{x}"#)
        XCTAssertTrue(defaultValue.diagnostics.isEmpty)
        var options = MathCompileOptions(); options.warnMathModeSout = true
        options.macroSet = MathMacroSet([.init(source:#"\def\S#1{\sout{#1}}"#, documentID:"strike.definition")])
        let expression = try engine.compile(#"\S{x}+\text{\sout{abc}}"#, options:options)
        XCTAssertEqual(expression.diagnostics.count, 1)
        XCTAssertEqual(expression.diagnostics.first?.code.rawValue, "mathVsSout")
        XCTAssertEqual(expression.diagnostics.first?.severity, .warning)
        XCTAssertTrue(expression.diagnostics.first?.ranges.contains { $0.documentID == "strike.definition" } == true)
        XCTAssertTrue(expression.diagnostics.first?.ranges.contains { $0.documentID == "math" } == true)
        XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("horizontalstrike"))
    }

}
