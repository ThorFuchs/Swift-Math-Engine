import Foundation
import Testing
@testable import SwiftMathTypst

/// One row of the mapping table: a formula, its mode and the Typst it becomes.
struct MappingCase: Decodable, CustomTestStringConvertible {
    let tex: String
    let mode: String
    let typst: String
    let fidelity: String
    let tag: String?
    var testDescription: String { "\(mode): \(tex)" }
}

let mappingCases: [MappingCase] = {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = (try? Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/Typst/mapping.json"))) ?? Data("[]".utf8)
    return (try? JSONDecoder().decode([MappingCase].self, from: data)) ?? []
}()

let engine = TypstEngine()

@Suite struct TypstMappingTests {
    @Test func fixtureIsLoaded() { #expect(mappingCases.count > 40) }

    @Test(arguments: mappingCases)
    func mapping(_ row: MappingCase) throws {
        let document = try engine.render(row.tex, mode: row.mode == "display" ? .display : .inline)
        #expect(document.body == row.typst)
        #expect(document.fidelity.rawValue == row.fidelity)
        #expect(document.tag == row.tag)
    }
}

@Suite struct TypstEngineTests {
    @Test func markupAddsDelimitersByMode() throws {
        #expect(try engine.render("x").markup == "$x$")
        #expect(try engine.render("x", mode: .display).markup == "$ x $")
    }

    @Test func versionMatchesTheEmbeddedTypst() {
        #expect(TypstEngine.typstVersion == "0.15.1")
    }

    @Test func approximationsCarryDiagnosticsWithSpans() throws {
        let document = try engine.render(#"a\smash{b}"#)
        #expect(document.fidelity == .approximate)
        let note = try #require(document.diagnostics.first)
        #expect(note.code == .fidelityLoss)
        #expect(note.component == .typst)
        #expect(note.featureID == "typst.box.smash")
        #expect(note.spans.contains { $0.start >= 1 })
    }

    @Test func strictPolicyRejectsApproximations() throws {
        #expect(throws: FormulaFailure.self) { try engine.render(#"\smash{b}"#, policy: .strict) }
        #expect(try engine.render(#"\frac ab"#, policy: .strict).fidelity == .exact)
    }

    @Test func failureReadsAsItsMessage() throws {
        do {
            _ = try engine.render(#"\smash{b}"#, policy: .strict)
            Issue.record("strict policy accepted an approximation")
        } catch let failure as FormulaFailure {
            #expect(failure.stage == .export)
            #expect(failure.errorDescription == failure.message)
            #expect(failure.description == failure.message)
            #expect(failure.localizedDescription == failure.message)
            #expect(String(describing: failure) == failure.message)
            let error: any Error = failure
            #expect((error as? any LocalizedError)?.errorDescription == "The formula has no exact Typst form")
        }
    }

    @Test func rejectedSourceFollowsThrowOnError() throws {
        #expect(throws: FormulaFailure.self) { try engine.render(#"\frac{a"#) }
        var options = RenderOptions()
        options.throwOnError = false
        let document = try engine.render(#"\frac{a"#, options: options)
        #expect(document.body == ##"text(fill: #rgb("#cc0000"), "\\frac{a")"##)
        #expect(document.fidelity == .approximate)
        #expect(throws: FormulaFailure.self) { try engine.render(#"\frac{a"#, options: options, policy: .strict) }
    }

    @Test func linksAreContentUnlessAsked() throws {
        var options = RenderOptions()
        options.trust = .all
        let plain = try engine.render(#"\href{https://example.com}{x}"#, options: options)
        #expect(plain.body == "x")
        #expect(plain.fidelity == .exact)
        #expect(plain.diagnostics.contains { $0.severity == .note && $0.featureID == "typst.link" })
        let linked = try engine.render(#"\href{https://example.com/"a"}{x}"#, options: options, links: true)
        #expect(linked.body == #"#link("https://example.com/%22a%22", $x$)"# || linked.body == #"#link("https://example.com/\"a\"", $x$)"#)
    }

    @Test func numberedLinesDropTheirNumbers() throws {
        let document = try engine.render(#"\begin{align} a &= b \\ c &= d \end{align}"#, mode: .display)
        #expect(document.tag == nil)
        #expect(document.fidelity == .approximate)
        #expect(document.body == #"a & \=b \ c & \=d"#)
    }

    @Test func macrosAreReturned() throws {
        let document = try engine.render(#"\gdef\R{\mathbb{R}} \R"#)
        #expect(document.macros[#"\R"#] != nil)
        #expect(document.body == "bb(R)")
    }

    /// The output is trusted Typst source in a document, so text from the
    /// formula must never become code: every `#` outside a string comes from a
    /// template of the exporter.
    @Test(arguments: [
        #"\text{#import "evil.typ": *}"#,
        #"\text{$#sys$}"#,
        ##"\#\$ \text{\#} \text{"\#"}"##,
        #"\operatorname{#x}"#,
        #"\text{\"}"#,
        ##"\mathrm{a\#b}"##,
    ])
    func sourceTextNeverBecomesCode(_ tex: String) throws {
        var options = RenderOptions()
        options.throwOnError = false
        let body = try engine.render(tex, options: options).body
        let templates = ["#none", "#true", "#false", "#rgb(\"#", "#h(", "#box(", "#hide(", "#context ", "#scale(", "#strike(", "#link(", "#("]
        var index = body.startIndex
        var inString = false
        while index < body.endIndex {
            let character = body[index]
            if character == "\\" {
                index = body.index(after: index)
                if index < body.endIndex { index = body.index(after: index) }
                continue
            }
            if character == "\"" { inString.toggle() }
            if !inString && character == "#" {
                let rest = body[index...]
                #expect(templates.contains { rest.hasPrefix($0) } || rest.dropFirst().first?.isNumber == true, "unexpected # in \(body)")
            }
            index = body.index(after: index)
        }
        #expect(!inString)
    }

    @Test func escapesEveryNonAlphanumeric() {
        #expect(TypstSyntax.escape("a->b") == #"a\-\>b"#)
        #expect(TypstSyntax.escape("ab12") == "a b 12")
        #expect(TypstSyntax.escape("\u{00A0}") == #"\u{A0}"#)
        #expect(TypstSyntax.string("a\"b\\c\n") == #""a\"b\\c\n""#)
    }

    @Test func singleItemsAcceptScriptsDirectly() {
        for item in ["x", #"\("#, #"\u{A0}"#, "12", #""ab""#, "frac(a, b)", "lim", #"class("normal", \,)"#] {
            #expect(TypstSyntax.isSingleItem(item), "\(item)")
        }
        for item in ["a b", "frac(a, b)c", "x^(2)", #""a" b"#, "#h(1em) x"] {
            #expect(!TypstSyntax.isSingleItem(item), "\(item)")
        }
    }

    @Test func classTableFollowsTypst() {
        #expect(TypstClass.of(":") == .relation)
        #expect(TypstClass.of("/") == .normal)
        #expect(TypstClass.of("+") == .vary)
        #expect(TypstClass.of("×") == .binary)
        #expect(TypstClass.of("∑") == .large)
        #expect(TypstClass.of("|") == .fence)
        #expect(TypstClass.of("a") == .normal)
    }

    @Test func fontPresetsSelectAllFourFamilies() {
        for preset in TypstFontPreset.allCases {
            let lines = preset.preamble.split(separator: "\n")
            #expect(lines.count == 4)
            #expect(preset.preamble.contains(preset.families.math))
        }
        #expect(TypstFontPreset.ibmPlex.families.math == "IBM Plex Math")
        #expect(TypstFontPreset.stix.families.text == "STIX Two Text")
        #expect(TypstFontPreset.computerModern.isBuiltIntoTypst)
    }
}

@Test func documentKeepsTheModeItWasRenderedIn() throws {
    let display = try TypstEngine().render("x", mode: .display)
    let inline = try TypstEngine().render("x")
    #expect(display.mode == .display && display.markup == "$ x $")
    #expect(inline.mode == .inline && inline.markup == "$x$")
}

@Test func unicodeScriptsAccentsAndTextExport() throws {
    #expect(try TypstEngine().render("x²").markup == (try TypstEngine().render("x^{2}").markup))
    #expect(try TypstEngine().render("試").markup.contains("\"試\""))
}
