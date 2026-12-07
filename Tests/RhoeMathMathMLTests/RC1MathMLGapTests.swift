import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import RhoeMathModel
@testable import RhoeMathMathML

@Test func m12AuthoredGapTokensAndProvenanceAcrossAll16Originals() throws {
    let expected = ["1pt": ("0.46em", "+0.3em"), "0pt": ("0.36em", "+0.3em"),
                    "-1pt": ("0.36em", "+0.2em"), "1em": ("1.36em", "+0.3em")]
    var count = 0
    for (row, original) in try M12Contract.cases() where row.family == "displayGap" {
        let document = try original.document
        guard let node = document.draft.nodes.first(where: { if case .table = $0.kind { true } else { false } }),
              case .table(let rows, let intent) = node.kind,
              let distance = intent.authoring?.rowDistances.first else { throw ContractError.invalid("Original gap owner missing") }
        let key = distance.length.value == -1 ? "-1pt" : distance.length.value == 0 ? "0pt"
            : distance.length.unit == .em ? "1em" : "1pt"
        let wanted = try #require(expected[key])
        let plan = try CoreW23DisplayGaps.plan(rows: rows, intent: intent, style: .display)
        #expect(plan.rows[0].strutDepth == wanted.0 && plan.rows[0].depthAdjustment == wanted.1)
        #expect(plan.rows[0].distance == distance && plan.roundedOrigins.isEmpty)
        #expect(plan.rows[1].strutDepth == "0.36em" && plan.rows[1].depthAdjustment == "+0em")
        let bundle = try M12Contract.exported(M12Contract.exporter().export(document, target: .presentationW23))
        let xml = try XMLDocument(xmlString: bundle.markup)
        let origin = try #require(xml.nodes(forXPath: "//*[@data-row-distance-origin]/@data-row-distance-origin").first?.stringValue)
        #expect(try JSONDecoder().decode(NotationOrigin.self, from: Data(origin.utf8)) == distance.origin)
        let padded = try xml.nodes(forXPath: "//*[local-name()='mtr'][1]/*[local-name()='mtd']/*[local-name()='mpadded']/@depth")
        #expect(padded.count == rows[0].count && padded.allSatisfy { $0.stringValue == wanted.1 })
        count += 1
    }
    #expect(count == 16)
}

@Test func m12GapDeepCellControlsAndFiniteNegativeBoundary() throws {
    let emitter = try M12Contract.exporter()
    for gap in ["-1pt", "0pt", "1pt", "1em"] {
        let text = "\\begin{align*}a&=\\frac{1}{\\frac{2}{3}}\\\\[" + gap + "]a&=b\\end{align*}"
        let document = try M12Contract.compile(text)
        let bundle = try M12Contract.exported(emitter.export(document, target: .presentationW23))
        let xml = try XMLDocument(xmlString: bundle.markup)
        // The deep fraction remains in flow beside the minimum strut, rather
        // than being replaced by a fixed-height cell or unconditional extra gap.
        #expect(try xml.nodes(forXPath: "//*[local-name()='mpadded']//*[local-name()='mfrac']").count == 2)
        #expect(try xml.nodes(forXPath: "//*[local-name()='mpadded']/*[local-name()='mrow']/*[local-name()='mspace'][@height='0.84em']").count == 4)
    }
    let tooNegative = try M12Contract.compile(#"\begin{align*}a&=b\\[-1em]a&=b\end{align*}"#)
    guard case .unsupported(let diagnostics) = try emitter.export(tooNegative, target: .presentationW23) else {
        Issue.record("Finite negative boundary must not clamp/drop gap"); return
    }
    #expect(diagnostics.contains { $0.message.contains("below zero") && !$0.spans.isEmpty })
    for (_, original) in try M12Contract.cases() where original.id == "a17-alignstar-gap-1pt" {
        let document = try original.document
        guard let node = document.draft.nodes.first(where: {
            if case .table = $0.kind { true } else { false }
        }), case .table(let rows, let intent) = node.kind else { throw ContractError.invalid("Missing original table") }
        #expect(throws: CoreW23DisplayGaps.Failure.self) { _ = try CoreW23DisplayGaps.plan(rows: rows, intent: intent, style: .script) }
    }
}

@Test func customStretchScalesBothMathMLStrutDimensions() throws {
    let source = SourceKey(documentID: "stretch-gap", revision: 1)
    let origin = NotationOrigin(spans: [.init(source: source, start: 0, end: 1)])
    let gap = TableRowDistance(row: 0, length: .init(value: 1, unit: .pt), origin: origin)
    let original = TableIntent(environment: .alignStar, columnAlignments: [.center], authoring: .init(rowDistances: [gap]))
    let stretched = TableIntent(environment: .alignStar, columnAlignments: [.center], authoring: .init(rowDistances: [gap]),
                                stretch: .init(value: 2, origin: origin))
    let rows = [[NodeID(rawValue: 0)], [NodeID(rawValue: 1)]]
    let old = try CoreW23DisplayGaps.plan(rows: rows, intent: original, style: .display)
    let new = try CoreW23DisplayGaps.plan(rows: rows, intent: stretched, style: .display)
    #expect(old.rows[0].strutHeight == "0.84em" && old.rows[0].strutDepth == "0.46em")
    #expect(new.rows[0].strutHeight == "1.68em" && new.rows[0].strutDepth == "0.82em")
}
