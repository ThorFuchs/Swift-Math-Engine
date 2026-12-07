import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import XCTest
import SwiftMathEngine

private final class CoreSuccessorXML: NSObject, XMLParserDelegate {
    var elements: [String] = []
    var violations: [String] = []
    let admitted: Set<String> = ["math", "semantics", "annotation", "mrow", "mi", "mn", "mo", "mspace", "mfrac", "msqrt", "mroot", "mtext", "msup", "msub", "msubsup", "munder", "mover", "munderover", "mstyle", "mtable", "mtr", "mtd"]
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        elements.append(name)
        if !admitted.contains(name) { violations.append("element " + name) }
        if attributes["class"] != nil || attributes["rowspacing"] != nil { violations.append("legacy attribute on " + name) }
        if let style = attributes["style"] {
            let fixedCell = name == "mtd" && ["text-align:left", "text-align:right"].contains(style)
            let fixedText = name == "mtext" && style.range(of: #"^font-family:(serif|sans-serif|monospace);font-weight:(normal|bold);font-style:(normal|italic)$"#, options: .regularExpression) != nil
            if !fixedCell && !fixedText { violations.append("unreviewed style on " + name) }
        }
        if let variant = attributes["mathvariant"], name != "mi" || variant != "normal" { violations.append("invalid mathvariant") }
        let global: Set<String> = ["xmlns", "displaystyle", "scriptlevel", "mathcolor", "mathbackground", "mathsize", "style", "id", "dir"]
        let local: [String: Set<String>] = ["math": ["display"], "annotation": ["encoding"], "mi": ["mathvariant"],
            "mo": ["form", "fence", "separator", "lspace", "rspace", "stretchy", "symmetric", "maxsize", "minsize", "largeop", "movablelimits"],
            "mfrac": ["linethickness"], "mspace": ["width", "height", "depth"],
            "munder": ["accentunder"], "mover": ["accent"], "munderover": ["accent", "accentunder"]]
        for key in attributes.keys where !key.hasPrefix("data-") && !global.contains(key) && !(local[name]?.contains(key) ?? false) {
            violations.append("invalid attribute " + key + " on " + name)
        }
    }
}

final class CoreSuccessorTests: XCTestCase {
    func testCoreSuccessorRepresentableComposition() throws {
        let engine = MathEngine()
        let cases: [(String, String)] = [
            (#"\begin{matrix}a&b\\c&\frac{x}{2}\end{matrix}"#, "mtable"),
            (#"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#, "mtable"),
            (#"\begin{smallmatrix}a&b\end{smallmatrix}"#, "mtable"),
            (#"\begin{cases}x&x>0\\-x&x<0\end{cases}"#, "mtable"),
            (#"\begin{array}{lr}a&b\\c&d\end{array}"#, "mtable"),
            (#"\textbf{bold $x$}"#, "mtext"),
            (#"\textcolor{red}{\frac{x}{2}}"#, "mfrac"),
            (#"\dfrac{x}{\sqrt{2}}"#, "mfrac"),
            (#"\binom{n}{2}"#, "mfrac"),
            (#"\genfrac{(}{)}{0pt}{1}{x}{y}"#, "mfrac"),
            (#"\genfrac{}{}{1pt}{}{x}{y}"#, "mfrac"),
            (#"\sum\limits_{i}^{n} x_i"#, "munderover"),
            (#"\sin{x}"#, "mi"),
            (#"\overset{a}{=}"#, "mover"),
            (#"\xrightarrow[g]{f}"#, "munderover"),
            (#"\hat{x}"#, "mover"),
            (#"\left(x+1\right)"#, "mo"),
            (#"\mathbf{x}+\mathbb{R}"#, "mi"),
            (#"\text{mass $x^2$}"#, "mtext")
        ]
        for (source, expected) in cases {
            do {
                let compiled = try engine.compile(source)
                let presentation = try engine.presentationMathML(compiled).markup
                let core = try engine.mathMLCore(compiled)
                XCTAssertTrue(core.stylesheet.isEmpty, source)
                XCTAssertTrue(core.markup.contains("<" + expected), source)
                XCTAssertTrue(core.markup.contains("<annotation encoding=\"application/x-tex\">" + source.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") + "</annotation>"), source)
                let inspector = CoreSuccessorXML(); let parser = XMLParser(data: Data(core.markup.utf8)); parser.delegate = inspector
                XCTAssertTrue(parser.parse(), source); XCTAssertEqual(inspector.violations, [], source)
                XCTAssertEqual(presentation, try engine.presentationMathML(compiled).markup, source)
            } catch { XCTFail("\(source): \(error)") }
        }
    }

    func testUnicodeAlphabetsAndCallerMacroProvenance() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\Bold#1{\mathbf{#1}}"#, documentID: "caller.alphabet")])
        let source = #"\Bold{x}+\mathbb{R}"#
        let compiled = try engine.compile(source, options: options)
        let core = try engine.mathMLCore(compiled)
        XCTAssertTrue(core.markup.contains("𝐱")); XCTAssertTrue(core.markup.contains("ℝ"))
        XCTAssertTrue(core.markup.contains("caller.alphabet"))
        XCTAssertTrue(core.markup.contains("<annotation encoding=\"application/x-tex\">" + source + "</annotation>"))
        XCTAssertFalse(core.markup.contains(#"\def\Bold"#)); XCTAssertTrue(core.stylesheet.isEmpty)
    }

    func testAlphabetProjectionUsesThePinnedLogicalUnicode() throws {
        let engine = MathEngine()
        let samples = [(#"\mathbf{x}"#, "𝐱"), (#"\mathbb{R}"#, "ℝ"), (#"\mathcal{A}"#, "𝒜"),
                       (#"\mathfrak{C}"#, "ℭ"), (#"\mathsf{a}"#, "𝖺"), (#"\mathtt{3}"#, "𝟹"),
                       (#"\mathit{3}"#, "3"), (#"\mathsfit{3}"#, "3")]
        for (source, scalar) in samples {
            let core = try engine.mathMLCore(engine.compile(source))
            XCTAssertTrue(core.markup.contains(">" + scalar + "</"), source)
            XCTAssertFalse(core.markup.contains("mathvariant=\"bold\""), source)
        }
        let onePoint = try engine.mathMLCore(engine.compile(#"\genfrac{}{}{1pt}{}{x}{y}"#))
        XCTAssertTrue(onePoint.markup.contains("linethickness=\"0.1em\""))
    }

    func testRegisteredArrowFamilyPreservesEachLogicalCarrier() throws {
        let engine = MathEngine()
        let arrows = [("xleftarrow", "←"), ("xrightarrow", "→"), ("xLeftarrow", "⇐"), ("xRightarrow", "⇒"),
            ("xleftrightarrow", "↔"), ("xLeftrightarrow", "⇔"), ("xhookleftarrow", "↩"), ("xhookrightarrow", "↪"),
            ("xtwoheadleftarrow", "↞"), ("xtwoheadrightarrow", "↠"), ("xleftharpoonup", "↼"), ("xrightharpoonup", "⇀"),
            ("xleftharpoondown", "↽"), ("xrightharpoondown", "⇁"), ("xleftrightharpoons", "⇋"), ("xrightleftharpoons", "⇌"),
            ("xtofrom", "⇄"), ("xmapsto", "↦"), ("xlongequal", "="), ("xrightleftarrows", "⇄"),
            ("xrightequilibrium", "⇌"), ("xleftequilibrium", "⇋")]
        for (command, scalar) in arrows {
            let core = try engine.mathMLCore(engine.compile("\\" + command + "[g]{f}"))
            XCTAssertTrue(core.markup.contains("<munderover"), command)
            XCTAssertTrue(core.markup.contains(">" + scalar + "</mo>"), command)
            XCTAssertTrue(core.markup.contains("width=\"0.3em\""), command)
            XCTAssertFalse(core.markup.contains("width=\"+0.6em\""), command)
        }
    }

    func testCoreSuccessorRefusesUnrepresentedTableFeaturesAndTags() throws {
        let engine = MathEngine()
        for source in [#"\begin{array}{c|c}a&b\end{array}"#, #"\begin{array}{c}a\\[2pt]b\end{array}"#, #"\colorbox{yellow}{x}"#] {
            XCTAssertThrowsError(try engine.mathMLCore(engine.compile(source)), source) { error in
                XCTAssertEqual((error as? MathOutputError)?.kind, .unsupported)
            }
        }
        var options = MathCompileOptions(); options.mode = .display
        let tagged = try engine.compile(#"x\tag{A}"#, options: options)
        XCTAssertThrowsError(try engine.mathMLCore(tagged)) { XCTAssertEqual(($0 as? MathOutputError)?.kind, .unsupported) }
    }
}
