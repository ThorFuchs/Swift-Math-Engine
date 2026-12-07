import XCTest
import SwiftMathEngine
#if canImport(FoundationXML)
import FoundationXML
#endif

private final class RulePaintObserver: NSObject, XMLParserDelegate {
    private var stack: [String?] = []
    private(set) var colors: [String?] = []
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let color = attributes["fill"] ?? stack.last ?? nil
        stack.append(color)
        if name == "rect" { colors.append(color) }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { _ = stack.popLast() }
}

final class TableCompositionTests: XCTestCase {
    func testStarredMatrixFamilyAndAlignment() throws {
        let engine = MathEngine()
        for environment in ["matrix*", "pmatrix*", "bmatrix*", "Bmatrix*", "vmatrix*", "Vmatrix*"] {
            for (option, alignment) in [("", "center"), ("[l]", "left"), ("[c]", "center"), ("[r]", "right")] {
                let source = "\\begin{" + environment + "}" + option + #"a&b\\c&d\end{"# + environment + "}"
                let expression = try engine.compile(source)
                let markup = try engine.presentationMathML(expression).markup
                XCTAssertTrue(markup.contains("text-align:" + alignment), source)
                XCTAssertEqual(expression.source, source)
            }
        }
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let source = #"\begin{pmatrix*}[r]\frac{x}{2}&\sqrt{y}\\a&\textcolor{red}{b}\end{pmatrix*}"#
            let results = try engine.withLayout(engine.compile(source), options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(results.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertTrue(String(decoding: results[0].data, as: UTF8.self).contains("rgb(100.0%,0%,0%)"))
        }
    }

    func testAlignedGatheredAndMacroGeneratedOptions() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\Right{[r]}"#, documentID: "caller.option"),
                                        .init(source: #"\def\Cell#1{\frac{#1}{2}}"#, documentID: "caller.cell"),
                                        .init(source: #"\def\Table{\begin{pmatrix*}[r]a&b\\c\end{pmatrix*}}"#, documentID: "caller.table")])
        let sources = [#"\begin{matrix*}\Right\Cell{x}&y\end{matrix*}"#,
                       #"\begin{aligned}x&-\Cell{y}\\a&=b\end{aligned}"#,
                       #"\begin{alignedat}{ 2 }x&=y&a&=b\end{alignedat}"#,
                       #"\begin{gathered}\sqrt{x}\\\Cell{y}\end{gathered}"#,
                       #"\begin{pmatrix}\begin{aligned}x&=y\end{aligned}&z\end{pmatrix}"#,
                       #"\begin{subarray}{l}x\\y\end{subarray}"#, #"\Table"#]
        for source in sources {
            let expression = try engine.compile(source, options: options)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("<mtable"), source)
            if source.contains(#"\Right"#) { XCTAssertTrue(markup.contains("text-align:right")); XCTAssertTrue(markup.contains("caller.option")) }
            if source == #"\Table"# { XCTAssertTrue(markup.contains("caller.table")); XCTAssertEqual(expression.source, source) }
            if source.contains("x&-") { XCTAssertTrue(markup.contains("data-effective-atom-class=\"binary\""), source) }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                XCTAssertTrue(try engine.svg(expression, options: layout).contains("<svg"), source)
            }
        }
    }

    func testTableOptionsRejectMalformedAndRecover() throws {
        let engine = MathEngine()
        for source in [#"\begin{matrix*}[q]x\end{matrix*}"#, #"\begin{matrix*}[rr]x\end{matrix*}"#,
                       #"\begin{alignedat}{0}x&=y\end{alignedat}"#, #"\begin{alignedat}{1}x&y&z\end{alignedat}"#,
                       #"\begin{gathered}x&y\end{gathered}"#, #"\begin{aligned}x&y\end{matrix}"#] {
            XCTAssertThrowsError(try engine.compile(source), source)
        }
        XCTAssertThrowsError(try engine.compile(#"\begin{alignedat}{999}x\end{alignedat}"#)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "resourceExhausted" } == true)
        }
        let retained = try engine.compile(#"\begin{aligned}x&=y\end{aligned}"#)
        XCTAssertThrowsError(try engine.mathMLCore(retained)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        XCTAssertNoThrow(try engine.presentationMathML(retained))
    }
    func testArrayRulesDistancesAndTrailingBreaks() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\Line{\hline}"#, documentID: "caller.line")])
        let source = #"\textcolor{red}{\begin{array}{|l:r|}\Line a&\frac{x}{2}\\\hdashline c&\sqrt{d}\\\hline\end{array}}"#
        let expression = try engine.compile(source, options: options)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("caller.line"))
        XCTAssertEqual(markup.components(separatedBy: "<mtr").count - 1, 2)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let results = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(results.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            let svg = String(decoding: results[0].data, as: UTF8.self)
            let observer = RulePaintObserver(), parser = XMLParser(data: Data(svg.utf8)); parser.delegate = observer
            XCTAssertTrue(parser.parse())
            XCTAssertTrue(observer.colors.contains("rgb(100.0%,0%,0%)"), "Table rules must inherit the source foreground")
            func height(_ separator: String) throws -> Double {
                let source = #"\begin{matrix}a"# + separator + #"b\end{matrix}"#
                return try engine.withLayout(engine.compile(source), options: layout, outputs: [.svg]) { $0[0].height }
            }
            let normal = try height(#"\\"#), larger = try height(#"\\[2pt]"#), smaller = try height(#"\\[-1pt]"#)
            XCTAssertGreaterThan(larger, normal); XCTAssertLessThan(smaller, normal)
        }
        let unsupportedGap = try engine.compile(#"\begin{matrix}a\\[2pt]b\end{matrix}"#)
        XCTAssertThrowsError(try engine.presentationMathML(unsupportedGap)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        let unsupported = try engine.compile(#"\begin{array}{|c|}a\\[-1pt]\hline\end{array}"#)
        XCTAssertThrowsError(try engine.presentationMathML(unsupported)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        let trailing = try engine.presentationMathML(engine.compile(#"\begin{matrix}a\\\end{matrix}"#)).markup
        XCTAssertEqual(trailing.components(separatedBy: "<mtr").count - 1, 1)
    }

    func testEmptyTablesAndTableLocalRowBreak() throws {
        let engine = MathEngine()
        for (source, count) in [(#"\begin{matrix}\end{matrix}"#, 0),
                                (#"\begin{matrix}{}\end{matrix}"#, 1),
                                (#"\begin{aligned}\end{aligned}"#, 1),
                                (#"\begin{matrix}a\cr b\cr\end{matrix}"#, 2)] {
            let markup = try engine.presentationMathML(engine.compile(source)).markup
            XCTAssertEqual(markup.components(separatedBy: "<mtr").count - 1, count, source)
        }
        let scoped = #"\def\cr{q}\begin{matrix}a\cr b\end{matrix}+\cr"#
        let markup = try engine.presentationMathML(engine.compile(scoped)).markup
        XCTAssertTrue(markup.contains(">q</mi>"))
        XCTAssertNoThrow(try engine.compile(#"\begin{array}c x\end{array}"#))
        XCTAssertThrowsError(try engine.compile(#"\begin{subarray}{r}x\end{subarray}"#))
    }

    func testAlignmentPairSpacingAndDisplayMode() throws {
        let engine = MathEngine()
        let aligned = #"\begin{aligned}x&=y&a&=b\end{aligned}"#
        let alignedat = #"\begin{alignedat}{2}x&=y&a&=b\end{alignedat}"#
        for mode in [MathMode.inline, .display] {
            var compile = MathCompileOptions(); compile.mode = mode
            let a = try engine.compile(aligned, options: compile), b = try engine.compile(alignedat, options: compile)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile; options.pointSize = 20
                let left = try engine.withLayout(a, options: options, outputs: [.svg]) { $0[0] }
                let right = try engine.withLayout(b, options: options, outputs: [.svg]) { $0[0] }
                XCTAssertEqual(left.width - right.width, 20, accuracy: 0.001)
            }
        }
    }

    func testRepeatedRulesHavePhysicalOutputAndExplicitMathMLRefusal() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\begin{array}{||c||}\hline\hline x\\\hline\hline\end{array}"#)
        XCTAssertThrowsError(try engine.presentationMathML(expression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            XCTAssertTrue(try engine.svg(expression, options: options).contains("<rect"))
        }
    }

    func testNestedScriptStyleTablesRender() throws {
        let engine = MathEngine()
        for source in [#"\sqrt{\begin{smallmatrix}a&b\\c&d\end{smallmatrix}}"#,
                       #"\sum_{\begin{subarray}{l}i\\j\end{subarray}}x"#] {
            let expression = try engine.compile(source)
            XCTAssertTrue(try engine.presentationMathML(expression).markup.contains("<mtable"), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                XCTAssertTrue(try engine.svg(expression, options: options).contains("<svg"), source)
            }
        }
    }

    func testCellColorScopesRestoreAtEveryBoundary() throws {
        let engine = MathEngine()
        let source = #"\begin{matrix}\color{red}a&b\\c&\textcolor{blue}{d}\end{matrix}"#
        let expression = try engine.compile(source)
        let markup = try engine.presentationMathML(expression).markup as NSString
        for (symbol, expected) in [("a", "#ff0000"), ("b", ""), ("c", ""), ("d", "#0000ff")] {
            let regex = try NSRegularExpression(pattern: #"<mi\b[^>]*>"# + symbol + #"</mi>"#)
            let match = try XCTUnwrap(regex.firstMatch(in: markup as String, range: NSRange(location: 0, length: markup.length)))
            let element = markup.substring(with: match.range)
            if expected.isEmpty { XCTAssertFalse(element.contains("mathcolor="), symbol) }
            else { XCTAssertTrue(element.contains("mathcolor=\"" + expected + "\""), symbol) }
        }
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let svg = try engine.svg(expression, options: options)
            XCTAssertTrue(svg.contains("rgb(100.0%,0%,0%)")); XCTAssertTrue(svg.contains("rgb(0%,0%,100.0%)"))
        }
    }

    func testMacroAwareDisplayEnvironmentsAndProvenance() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display
        options.macroSet = MathMacroSet([
            .init(source: #"\def\Env{align*}"#, documentID: "caller.environment"),
            .init(source: #"\def\PairCount{2}"#, documentID: "caller.count"),
            .init(source: #"\def\Cell#1{\frac{#1}{2}}"#, documentID: "caller.cell"),
            .init(source: #"\def\Display{\begin{gather*}\sqrt{x}\\\Cell{y}\end{gather*}}"#, documentID: "caller.display")
        ])
        let sources = [
            #"\begin{\Env}x&=\Cell{y}\\a&=\sqrt{b}\end{\Env}"#,
            #"\begin{alignat*}{\PairCount}a&=b&c&=d\end{alignat*}"#,
            #"\begin{equation*}\begin{split}x&=\frac{1}{2}\\y&=\sqrt{z}\end{split}\end{equation*}"#,
            #"\begin{align*}\begin{pmatrix}a&b\\c&d\end{pmatrix}&=\Cell{x}\end{align*}"#,
            #"\Display"#
        ]
        for source in sources {
            let compiled = try engine.compile(source, options: options)
            XCTAssertEqual(compiled.source, source)
            let markup = try engine.presentationMathML(compiled).markup
            XCTAssertTrue(markup.contains("<mtable"), source)
            if source.contains(#"\Env"#) { XCTAssertTrue(markup.contains("caller.environment")) }
            if source == #"\Display"# { XCTAssertTrue(markup.contains("caller.display")) }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                let output = try engine.withLayout(compiled, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(output.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"], source)
            }
        }
    }

    func testDisplayRowSpacingAndScopedColor() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display
        let plain = try engine.compile(#"\begin{align*}\textcolor{red}{x}&=y\\a&=\sqrt{b}\end{align*}"#, options: options)
        let spaced = try engine.compile(#"\begin{align*}\textcolor{red}{x}&=y\\[2pt]a&=\sqrt{b}\end{align*}"#, options: options)
        let markup = try engine.presentationMathML(spaced).markup
        XCTAssertTrue(markup.contains("data-row-distance-origin"))
        XCTAssertTrue(markup.contains("mathcolor"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let a = try engine.withLayout(plain, options: layout, outputs: [.svg]) { $0[0] }
            let b = try engine.withLayout(spaced, options: layout, outputs: [.svg]) { $0[0] }
            XCTAssertGreaterThan(b.height, a.height)
            XCTAssertTrue(String(decoding: b.data, as: UTF8.self).contains("rgb(100.0%,0%,0%)"))
        }
    }

    func testDisplayEnvironmentRefusalsAndRecovery() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display
        for source in [#"\begin{alignat*}{0}x&=y\end{alignat*}"#,
                       #"\begin{alignat*}{1}x&y&z\end{alignat*}"#,
                       #"\begin{split}x&y&z\end{split}"#,
                       #"\begin{equation*}x\\y\end{equation*}"#,
                       #"\begin{align*}x\end{gather*}"#,
                       #"\begin{align}x&=y\end{align}"#,
                       #"\begin{align*}x&=y\tag{1}\end{align*}"#] {
            XCTAssertThrowsError(try engine.compile(source, options: options), source)
        }
        XCTAssertThrowsError(try engine.compile(#"\begin{align*}x&=y\end{align*}"#))
        let recovered = try engine.compile(#"\begin{align*}x&=y\end{align*}"#, options: options)
        XCTAssertNoThrow(try engine.presentationMathML(recovered))
        XCTAssertThrowsError(try engine.mathMLCore(recovered)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
    }

    func testTableAuthoringInvalidInputAndBudgets() throws {
        let engine = MathEngine()
        XCTAssertThrowsError(try engine.compile(#"\def\arraystretch{2}\begin{matrix}x\end{matrix}"#)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" } == true)
        }
        XCTAssertNoThrow(try engine.compile(#"\def\arraystretch{2}\begin{cases}x\end{cases}"#))
        let padded = try engine.presentationMathML(engine.compile(#"\begin{array}{|c|c|}x\end{array}"#)).markup
        XCTAssertEqual(padded.components(separatedBy: "<mtd").count - 1, 2)
        for source in [#"\begin{array}{@{}c}x\end{array}"#,
                       #"\begin{matrix}x\hline y\end{matrix}"#, #"\begin{matrix}x\\[2mm]y\end{matrix}"#,
                       #"\begin{matrix}x\\[nope]y\end{matrix}"#] {
            XCTAssertThrowsError(try engine.compile(source), source)
        }
        for (source, expected) in [(#"\begin{array}{z}x\end{array}"#, "invalidSyntax"),
                                   (#"\begin{matrix}x\\[2mm]y\end{matrix}"#, "unsupportedFeature")] {
            XCTAssertThrowsError(try engine.compile(source)) { error in
                XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == expected } == true, source)
            }
        }
        var limited = MathCompileOptions(); limited.limits.tokens = 80
        let input = #"\begin{array}{|c|}"# + String(repeating: #"x\\"#, count: 40) + #"y\end{array}"#
        XCTAssertThrowsError(try engine.compile(input, options: limited)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "resourceExhausted" } == true)
        }
        XCTAssertNoThrow(try engine.compile(#"\begin{array}{|c|}x\end{array}"#))
    }

}
