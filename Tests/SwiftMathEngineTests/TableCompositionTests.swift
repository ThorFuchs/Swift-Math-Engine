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
        let core = try engine.mathMLCore(retained)
        XCTAssertTrue(core.markup.contains("<mtable")); XCTAssertTrue(core.markup.contains("text-align:right"))
        XCTAssertTrue(core.stylesheet.isEmpty)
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
                       #"\begin{align*}x&=y\label{eq:x}\end{align*}"#] {
            XCTAssertThrowsError(try engine.compile(source, options: options), source)
        }
        XCTAssertThrowsError(try engine.compile(#"\begin{align*}x&=y\end{align*}"#))
        let recovered = try engine.compile(#"\begin{align*}x&=y\end{align*}"#, options: options)
        XCTAssertNoThrow(try engine.presentationMathML(recovered))
        XCTAssertThrowsError(try engine.mathMLCore(recovered)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
    }

    func testNumberedAlignmentAndExplicitTags() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display
        options.startingEquationNumber = 7
        options.macroSet = MathMacroSet([.init(source: #"\def\mytag{\tag{A}}"#, documentID: "caller.tag")])
        let source = #"\begin{align}x&=1\\y&=2\mytag\\z&=3\notag\\w&=4\end{align}"#
        let expression = try engine.compile(source, options: options)
        XCTAssertEqual(expression.source, source)
        XCTAssertEqual(expression.nextEquationNumber, 9)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("caller.tag"))
        XCTAssertTrue(markup.contains("data-display-environment=\"align\""))
        XCTAssertTrue(markup.contains(">7<"))
        XCTAssertTrue(markup.contains(">8<"))
        XCTAssertTrue(markup.contains(">A<"))
        XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let rendered = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(rendered.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
        }
    }

    func testEquationNumberingScopeAndExplicitTagVariants() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display; options.startingEquationNumber = 13
        let sources = [#"\begin{equation}x=1\end{equation}"#,
                       #"\begin{gather}x\\y\nonumber\\z\end{gather}"#,
                       #"\begin{alignat}{1}x&=1\end{alignat}"#,
                       #"\begin{align*}x&=\frac12\tag*{A}\\y&=\sqrt2\tag{B}\end{align*}"#,
                       #"\begin{equation}\begin{split}x&=1\\y&=2\end{split}\tag{P}\end{equation}"#,
                       #"\begin{equation*}x\tag{Eq $y^2$}\end{equation*}"#,
                       #"\begin{equation*}x\tag{}\end{equation*}"#,
                       #"\begin{equation*}x\tag*{}\end{equation*}"#]
        for source in sources {
            let expression = try engine.compile(source, options: options)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("rhoe-equation-tag"), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                XCTAssertTrue(try engine.svg(expression, options: layout).contains("<svg"), source)
            }
        }
        let explicit = try engine.compile(sources[3], options: options)
        XCTAssertEqual(explicit.nextEquationNumber, 13)
        let markup = try engine.presentationMathML(explicit).markup
        XCTAssertTrue(markup.contains(">A<")); XCTAssertTrue(markup.contains(">B<"))
        let tagCells = markup.components(separatedBy: "class=\"rhoe-equation-tag\"").dropFirst().map { $0.components(separatedBy: "</mtd>")[0] }
        XCTAssertEqual(tagCells.count, 2)
        XCTAssertFalse(tagCells[0].contains(">(</mtext>"))
        XCTAssertTrue(tagCells[1].contains(">(</mtext>")); XCTAssertTrue(tagCells[1].contains(">)</mtext>"))
        let override = try engine.compile(#"\begin{align}x&=1\notag\tag * {C}\\y&=2\end{align}"#, options: options)
        XCTAssertEqual(override.nextEquationNumber, 14)
        let overrideMarkup = try engine.presentationMathML(override).markup
        XCTAssertTrue(overrideMarkup.contains(">C<")); XCTAssertTrue(overrideMarkup.contains(">1<")); XCTAssertTrue(overrideMarkup.contains(">3<"))
        let numbered = try engine.compile(sources[1], options: options)
        XCTAssertEqual(numbered.nextEquationNumber, 15)
        var next = options; next.startingEquationNumber = numbered.nextEquationNumber
        XCTAssertEqual(try engine.compile(sources[0], options: next).nextEquationNumber, 16)
    }

    func testTagExpandsAfterCellScopeCloses() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display
        let source = #"\def\T{A}\begin{equation*}\def\T{B}\tag{\T}x\end{equation*}"#
        let markup = try engine.presentationMathML(engine.compile(source, options: options)).markup
        XCTAssertTrue(markup.contains(">A<"))
        XCTAssertFalse(markup.contains(">B<"))
        let global = #"\def\T{A}\begin{equation*}\tag{\T}\gdef\T{B}x\end{equation*}"#
        let globalMarkup = try engine.presentationMathML(engine.compile(global, options: options)).markup
        XCTAssertTrue(globalMarkup.contains(">B<"))
    }

    func testEquationLabelsRespectLayoutAndMacroShadowing() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display
        let plain = try engine.compile(#"\begin{equation*}x\end{equation*}"#, options: options)
        let tagged = try engine.compile(#"\begin{equation*}x\tag{A}\end{equation*}"#, options: options)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let a = try engine.withLayout(plain, options: layout, outputs: [.svg]) { $0[0] }
            let b = try engine.withLayout(tagged, options: layout, outputs: [.svg]) { $0[0] }
            XCTAssertGreaterThan(b.width, a.width)
            XCTAssertNotEqual(a.data, b.data)
        }
        let shadowed = #"\def\tag#1{#1}\def\notag{q}\begin{align}x&=\tag{Q}\notag\end{align}"#
        let result = try engine.compile(shadowed, options: options)
        XCTAssertEqual(result.nextEquationNumber, 2)
        let markup = try engine.presentationMathML(result).markup
        XCTAssertTrue(markup.contains(">Q<")); XCTAssertTrue(markup.contains(">q<")); XCTAssertTrue(markup.contains(">1<"))
        let nested = #"\begin{equation}\begin{split}x&=1\\y&=2\end{split}\end{equation}"#
        XCTAssertEqual(try engine.compile(nested, options: options).nextEquationNumber, 2)
        let siblings = #"\begin{equation}x\end{equation}+\begin{equation}y\end{equation}"#
        XCTAssertEqual(try engine.compile(siblings, options: options).nextEquationNumber, 3)
        let innerTag = #"\begin{equation}\begin{matrix}x\tag{M}\end{matrix}\end{equation}"#
        let inner = try engine.compile(innerTag, options: options)
        XCTAssertEqual(inner.nextEquationNumber, 1)
        XCTAssertTrue(try engine.presentationMathML(inner).markup.contains(">M<"))
    }

    func testStandaloneDisplayTagsAndMacroProvenance() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display; options.startingEquationNumber = 9
        options.macroSet = MathMacroSet([.init(source: #"\def\T{\tag*{Label $x^2$}}"#, documentID: "caller.standalone")])
        for source in [#"\frac{x}{2}+\sqrt y\tag{A}"#, #"x+1\T"#, #"\tag*{}"#, #"\begin{matrix}x&y\end{matrix}\tag{M}"#] {
            let expression = try engine.compile(source, options: options)
            XCTAssertEqual(expression.source, source)
            XCTAssertEqual(expression.nextEquationNumber, 9)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("rhoe-equation-tag"), source)
            XCTAssertTrue(markup.contains("data-display-tag=\"standalone\""))
            XCTAssertThrowsError(try engine.mathMLCore(expression)) { error in
                XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
            }
            if source.contains(#"\T"#) { XCTAssertTrue(markup.contains("caller.standalone")) }
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                let outputs = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            }
        }
        let scoped = #"\def\T{A}{\def\T{B}x\tag{\T}}"#
        let markup = try engine.presentationMathML(engine.compile(scoped, options: options)).markup
        XCTAssertTrue(markup.contains(">A<")); XCTAssertFalse(markup.contains(">B<"))
        XCTAssertThrowsError(try engine.compile(#"x\tag{A}\tag{B}"#, options: options))
        XCTAssertThrowsError(try engine.compile(#"x\tag{A}"#))
    }

    func testStandaloneSuppressionsPreserveGeometryAndCounter() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display; options.startingEquationNumber = 41
        let plain = try engine.compile(#"\frac{x}{2}+\sqrt y"#, options: options)
        let sources = [#"\frac{x}{2}\notag+\sqrt y"#,
                       #"\nonumber\frac{x}{2}+\sqrt y"#,
                       #"\def\S{\notag}\frac{x}{2}\S+\sqrt y"#,
                       #"\frac{x}{2}{\notag}+\sqrt y\nonumber"#]
        for source in sources {
            let expression = try engine.compile(source, options: options)
            XCTAssertEqual(expression.nextEquationNumber, 41, source)
            XCTAssertEqual(expression.source, source)
            let mathml = try engine.presentationMathML(expression).markup
            XCTAssertTrue(mathml.contains("<mfrac"), source); XCTAssertTrue(mathml.contains("<msqrt"), source)
            XCTAssertFalse(mathml.contains("rhoe-equation-tag"), source)
            XCTAssertTrue(try engine.mathMLCore(expression).markup.contains("<mfrac"), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                let baseline = try engine.withLayout(plain, options:layout, outputs:[.svg]) { $0[0] }
                let output = try engine.withLayout(expression, options:layout, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
                XCTAssertEqual(output.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                XCTAssertEqual(output[0].width, baseline.width, accuracy:0.0001, source)
                XCTAssertEqual(output[0].height, baseline.height, accuracy:0.0001, source)
                XCTAssertEqual(output[0].baseline, baseline.baseline, accuracy:0.0001, source)
            }
        }
        for source in [#"x\notag\tag{A}"#, #"x\tag{A}\nonumber"#] {
            let tagged = try engine.compile(source, options:options)
            XCTAssertEqual(tagged.nextEquationNumber, 41)
            XCTAssertTrue(try engine.presentationMathML(tagged).markup.contains("rhoe-equation-tag"))
        }
        let empty = try engine.compile(#"\notag"#, options:options)
        XCTAssertEqual(empty.nextEquationNumber, 41)
        XCTAssertNoThrow(try engine.presentationMathML(empty))
        let next = try engine.compile(#"\notag\begin{equation}x\end{equation}"#, options:options)
        XCTAssertEqual(next.nextEquationNumber, 42)
        let inline = try engine.compile(#"x\notag+\nonumber y"#)
        XCTAssertTrue(try engine.presentationMathML(inline).markup.contains("<mi"))
        XCTAssertTrue(try engine.mathMLCore(inline).markup.contains("<mi"))
        XCTAssertEqual(inline.nextEquationNumber, 1)
        let plainInline = try engine.compile("x+y")
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let suppressed = try engine.withLayout(inline, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            let plain = try engine.withLayout(plainInline, options: layout, outputs: [.svg]) { $0[0] }
            XCTAssertEqual(suppressed[0].width, plain.width, accuracy: 0.0001)
            XCTAssertEqual(suppressed[0].height, plain.height, accuracy: 0.0001)
        }
        XCTAssertThrowsError(try engine.compile(#"x\tag{A}"#))
        XCTAssertNoThrow(try engine.compile(#"x+1"#, options:options))
        XCTAssertNoThrow(try engine.compile(#"\color{red}\left(x\right)"#, options:options))
        XCTAssertThrowsError(try engine.compile(#"\color{red}\let\saved=\current@color x"#, options:options)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" } == true)
        }
    }

    func testWidthAwareEquationTagsUseSharedGeometry() throws {
        let engine = MathEngine()
        let source = #"\begin{align}x&=\frac{1}{2}\tag{A}\\y&=\sqrt{z}\tag*{B}\end{align}"#
        var right = MathCompileOptions(); right.mode = .display; right.startingEquationNumber = 8
        var left = right; left.equationTagSide = .left
        let r = try engine.compile(source, options:right), l = try engine.compile(source, options:left)
        XCTAssertEqual(r.nextEquationNumber, 8); XCTAssertEqual(l.nextEquationNumber, 8)
        let markup = try engine.presentationMathML(r).markup
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var intrinsic = MathLayoutOptions(); intrinsic.profile = profile
            let before = try engine.withLayout(r, options:intrinsic, outputs:[.svg]) { $0[0] }
            var wide = intrinsic; wide.availableWidth = 300
            let output = try engine.withLayout(r, options:wide, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
            let opposite = try engine.withLayout(l, options:wide, outputs:[.svg]) { $0[0] }
            XCTAssertEqual(output.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            XCTAssertEqual(output[0].width, 304, accuracy:0.01)
            XCTAssertLessThan(before.width, output[0].width)
            XCTAssertEqual(output[0].height, opposite.height, accuracy:0.01)
            XCTAssertNotEqual(output[0].data, opposite.data)
            XCTAssertEqual(try engine.presentationMathML(r).markup, markup)
            let untagged = try engine.compile(#"\frac{x}{2}"#, options:right)
            let centered = try engine.withLayout(untagged, options:wide, outputs:[.svg]) { $0[0] }
            XCTAssertEqual(centered.width, 304, accuracy:0.01)
            let nested = try engine.compile(#"\begin{equation}\textcolor{red}{\begin{matrix}a&b\\c&d\end{matrix}}\tag{N}\end{equation}"#, options:right)
            let nestedOutput = try engine.withLayout(nested, options:wide, outputs:[.svg, .png(pixelsPerPoint:1), .pdf]) { $0 }
            XCTAssertEqual(nestedOutput[0].width, 304, accuracy:0.01)
            XCTAssertEqual(nestedOutput.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
            var narrow = intrinsic; narrow.availableWidth = 10
            XCTAssertThrowsError(try engine.svg(r, options:narrow)) { error in
                XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
            }
        }
        var unsupported = MathLayoutOptions(); unsupported.availableWidth = 300
        XCTAssertThrowsError(try engine.svg(engine.compile("x"), options:unsupported)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
        }
        for invalid in [0.0, -1.0, .infinity, .nan] {
            var layout = MathLayoutOptions(); layout.availableWidth = invalid
            XCTAssertThrowsError(try engine.svg(r, options:layout))
        }
    }

    func testIntrinsicLeftAndRightEquationTags() throws {
        let engine = MathEngine()
        let source = #"\begin{align}x&=1\tag{A}\\y&=\sqrt2\notag\end{align}"#
        var right = MathCompileOptions(); right.mode = .display
        var left = right; left.equationTagSide = .left
        let leftExpression = try engine.compile(source, options: left)
        let rightExpression = try engine.compile(source, options: right)
        let leftMarkup = try engine.presentationMathML(leftExpression).markup
        let rightMarkup = try engine.presentationMathML(rightExpression).markup
        let lrow = try XCTUnwrap(leftMarkup.components(separatedBy: "<mtr").dropFirst().first)
        let rrow = try XCTUnwrap(rightMarkup.components(separatedBy: "<mtr").dropFirst().first)
        XCTAssertLessThan(try XCTUnwrap(lrow.range(of: "rhoe-equation-tag")).lowerBound, try XCTUnwrap(lrow.range(of: "text-align:right\"")).lowerBound)
        XCTAssertGreaterThan(try XCTUnwrap(rrow.range(of: "rhoe-equation-tag")).lowerBound, try XCTUnwrap(rrow.range(of: "text-align:right\"")).lowerBound)
        XCTAssertEqual(leftMarkup.components(separatedBy: "rhoe-equation-tag").count - 1, 2)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let a = try engine.withLayout(leftExpression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            let b = try engine.withLayout(rightExpression, options: layout, outputs: [.svg]) { $0[0] }
            XCTAssertEqual(a[0].width, b.width, accuracy: 0.001)
            XCTAssertEqual(a[0].height, b.height, accuracy: 0.001)
            XCTAssertNotEqual(a[0].data, b.data)
            XCTAssertEqual(a.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
        }
        let standalone = try engine.compile(#"x\tag{L}"#, options: left)
        let standaloneMarkup = try engine.presentationMathML(standalone).markup
        XCTAssertTrue(standaloneMarkup.contains("data-display-tag=\"standalone\""))
        XCTAssertFalse(standaloneMarkup.contains("data-display-environment=\"equation*\""))
    }

    func testEquationTagErrorsAndRecovery() throws {
        let engine = MathEngine()
        var options = MathCompileOptions(); options.mode = .display
        for source in [#"\begin{align}x&=1\tag{a}\tag{b}\end{align}"#,
                       #"\begin{equation}x\tag{a\end{equation}"#,
                       #"\begin{alignat}{1}x&=y&z\end{alignat}"#,
                       #"\begin{equation}x\\y\end{equation}"#] {
            XCTAssertThrowsError(try engine.compile(source, options: options), source)
        }
        XCTAssertThrowsError(try engine.compile(#"\tag{a}"#))
        let tagSuppression = try engine.compile(#"\begin{align}x&=1\tag{$y\notag$}\\z&=2\end{align}"#, options: options)
        XCTAssertEqual(tagSuppression.nextEquationNumber, 2)
        let trailing = try engine.compile(#"\begin{align}x&=1\\\notag\end{align}"#, options: options)
        XCTAssertEqual(trailing.nextEquationNumber, 2)
        let trailingMarkup = try engine.presentationMathML(trailing).markup
        XCTAssertEqual(trailingMarkup.components(separatedBy: "<mtr").count - 1, 1)
        var invalid = options; invalid.startingEquationNumber = 0
        XCTAssertThrowsError(try engine.compile("x", options: invalid)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "invalidEquationNumber" } == true)
        }
        var overflow = options; overflow.startingEquationNumber = .max
        XCTAssertThrowsError(try engine.compile(#"\begin{equation}x\end{equation}"#, options: overflow)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "resourceExhausted" } == true)
        }
        var limited = options; limited.limits.expansionSteps = 8
        let recursive = #"\def\R{\R}\begin{equation*}x\tag{\R}\end{equation*}"#
        XCTAssertThrowsError(try engine.compile(recursive, options: limited)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "resourceExhausted" } == true)
        }
        XCTAssertNoThrow(try engine.compile(#"\begin{equation}x\end{equation}"#, options: options))
    }

    func testRequestLocalArrayStretch() throws {
        let engine = MathEngine()
        let plain = try engine.compile(#"\begin{matrix}a\\b\end{matrix}"#)
        let expanded = try engine.compile(#"\def\S{2}\def\arraystretch{\S}\begin{matrix}a\\b\end{matrix}"#)
        let markup = try engine.presentationMathML(expanded).markup
        let spacing = try XCTUnwrap(markup.components(separatedBy: "rowspacing=\"").dropFirst().first?.components(separatedBy: "em\"").first.flatMap(Double.init))
        XCTAssertEqual(spacing, 1.16, accuracy: 1e-12)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let a = try engine.withLayout(plain, options: options, outputs: [.svg]) { $0[0] }
            let b = try engine.withLayout(expanded, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertGreaterThan(b[0].height, a.height)
            XCTAssertEqual(b.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
        }
        let scoped = try engine.compile(#"\def\arraystretch{2}{\def\arraystretch{3}\begin{matrix}a\\b\end{matrix}}\begin{matrix}a\\b\end{matrix}"#)
        let scopedMarkup = try engine.presentationMathML(scoped).markup
        let values = scopedMarkup.components(separatedBy: "rowspacing=\"").dropFirst().compactMap { $0.components(separatedBy: "em\"").first.flatMap(Double.init) }
        XCTAssertEqual(values.count, 2)
        if values.count == 2 { XCTAssertEqual(values[0], 2.16, accuracy: 1e-12); XCTAssertEqual(values[1], 1.16, accuracy: 1e-12) }
        var caller = MathCompileOptions()
        caller.macroSet = MathMacroSet([.init(source: #"\def\arraystretch{1.5}"#, documentID: "caller.stretch")])
        XCTAssertTrue(try engine.presentationMathML(engine.compile(#"\begin{matrix}x\\y\end{matrix}"#, options: caller)).markup.contains("rowspacing="))
        var display = MathCompileOptions(); display.mode = .display
        let withGap = try engine.compile(#"\def\arraystretch{2}\begin{align}x&=1\\[2mm]y&=2\end{align}"#, options: display)
        let gapMarkup = try engine.presentationMathML(withGap).markup
        XCTAssertTrue(gapMarkup.contains("data-row-distance-origin"))
        XCTAssertTrue(gapMarkup.contains("height=\"1.68em\""))
        for spelling in ["1.5suffix", "15e-1", "1.5e"] {
            let value = try engine.compile(#"\def\arraystretch{"# + spelling + #"}\begin{matrix}a\\b\end{matrix}"#)
            let output = try engine.presentationMathML(value).markup
            let actual = try XCTUnwrap(output.components(separatedBy: "rowspacing=\"").dropFirst().first?.components(separatedBy: "em\"").first.flatMap(Double.init))
            XCTAssertEqual(actual, 0.66, accuracy: 1e-12, spelling)
        }
        let rounded = try engine.compile(#"\def\arraystretch{1.234567}\begin{matrix}a\\b\end{matrix}"#)
        XCTAssertTrue(try engine.presentationMathML(rounded).markup.contains("rowspacing=\"0.3946em\""))
        var bounded = MathCompileOptions(); bounded.limits.expansionSteps = 8
        XCTAssertThrowsError(try engine.compile(#"\def\arraystretch{\arraystretch}\begin{matrix}x\end{matrix}"#, options: bounded))
        for invalid in ["0", "-1", "abc"] {
            XCTAssertThrowsError(try engine.compile(#"\def\arraystretch{"# + invalid + #"}\begin{matrix}x\end{matrix}"#))
        }
        XCTAssertNoThrow(try engine.compile(#"\def\arraystretch{0}\begin{cases}x\end{cases}"#))
        XCTAssertNoThrow(try engine.compile(#"\begin{matrix}x\end{matrix}"#))
    }

    func testMacroAwareSubstackComposition() throws {
        let engine = MathEngine()
        for source in [#"\sum_{\substack{i=1\\j=2}} x"#,
                       #"\def\S{\substack{a\\\frac{b}{c}}}\sqrt{\S}+y"#,
                       #"\substack{\begin{matrix}a&b\end{matrix}\\c}"#,
                       #"\substack{}+z"#] {
            let expression = try engine.compile(source)
            XCTAssertEqual(expression.source, source)
            let markup = try engine.presentationMathML(expression).markup
            XCTAssertTrue(markup.contains("<mtable"), source)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let svg = try engine.withLayout(expression, options: options, outputs: [.svg]) { $0[0] }
                XCTAssertFalse(svg.data.isEmpty)
            }
        }
        let ruled = try engine.compile(#"\substack{\hline a\\\hdashline b}"#)
        XCTAssertTrue(try engine.presentationMathML(ruled).markup.contains("mtable"))
        let spaced = try engine.compile(#"\substack{a\\[2mm]b}"#)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let svg = try engine.withLayout(spaced, options: options, outputs: [.svg]) { $0[0] }
            XCTAssertGreaterThan(svg.height, 0)
        }
        XCTAssertNoThrow(try engine.compile(#"\substack x+y"#))
        XCTAssertThrowsError(try engine.compile(#"\def\begin#1{x}\substack{a}"#)) { error in
            XCTAssertTrue((error as? MathCompilationError)?.diagnostics.contains { $0.code.rawValue == "unsupportedFeature" } == true)
        }
        XCTAssertThrowsError(try engine.compile(#"\substack{a&b}"#))
        XCTAssertThrowsError(try engine.compile(#"\substack{a"#))
        XCTAssertNoThrow(try engine.compile(#"\substack{a\\b}+x"#))
        let shadowed = try engine.presentationMathML(engine.compile(#"\def\substack#1{#1} \substack{x}"#)).markup
        XCTAssertFalse(shadowed.contains("<mtable"))
    }

    func testExtendedRowDistanceUnits() throws {
        let engine = MathEngine()
        for unit in ["pt", "mm", "cm", "in", "bp", "pc", "dd", "cc", "nd", "nc", "sp", "px", "em", "ex", "mu"] {
            let source = #"\begin{matrix}x\\[1"# + unit + #"]y\end{matrix}"#
            XCTAssertNoThrow(try engine.compile(source), unit)
        }
        var options = MathCompileOptions(); options.mode = .display
        let expression = try engine.compile(#"\def\G{2mm}\begin{align}x&=1\\[\G]y&=2\end{align}"#, options: options)
        let markup = try engine.presentationMathML(expression).markup
        XCTAssertTrue(markup.contains("data-row-distance-origin"))
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let rendered = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
            XCTAssertEqual(rendered.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
        }
        let units = ["pt", "mm", "cm", "in", "bp", "pc", "dd", "cc", "nd", "nc", "sp", "px", "em", "ex", "mu"]
        let allRows = #"\begin{align}"# + units.map { #"x&=1\\[0.01"# + $0 + "]" }.joined() + #"y&=2\end{align}"#
        let all = try engine.compile(allRows, options: options)
        XCTAssertEqual(try engine.presentationMathML(all).markup.components(separatedBy: "data-row-distance-origin").count - 1, units.count)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            let svg = try engine.withLayout(all, options: layout, outputs: [.svg]) { $0[0] }
            XCTAssertGreaterThan(svg.height, 0)
        }
        XCTAssertThrowsError(try engine.compile(#"\begin{matrix}x\\[2zz]y\end{matrix}"#))
        XCTAssertNoThrow(try engine.compile("x"))
    }

    func testTableAuthoringInvalidInputAndBudgets() throws {
        let engine = MathEngine()
        XCTAssertNoThrow(try engine.compile(#"\def\arraystretch{2}\begin{cases}x\end{cases}"#))
        let padded = try engine.presentationMathML(engine.compile(#"\begin{array}{|c|c|}x\end{array}"#)).markup
        XCTAssertEqual(padded.components(separatedBy: "<mtd").count - 1, 2)
        for source in [#"\begin{array}{@{}c}x\end{array}"#,
                       #"\begin{matrix}x\hline y\end{matrix}"#,
                       #"\begin{matrix}x\\[nope]y\end{matrix}"#] {
            XCTAssertThrowsError(try engine.compile(source), source)
        }
        for (source, expected) in [(#"\begin{array}{z}x\end{array}"#, "invalidSyntax")] {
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
