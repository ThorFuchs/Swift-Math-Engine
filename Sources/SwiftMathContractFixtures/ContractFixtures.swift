import Foundation
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit

/// Test infrastructure. Source strings come only from FixtureKit's single catalogue.
package enum ContractFixtures {
    package static func notation(fixtureID: String) throws -> ValidatedNotationDocument {
        let catalog = try FixtureCatalog.load()
        try FixtureCatalogAdmission.current().validate(catalog)
        guard let fixture = catalog.groups.flatMap(\.fixtures).first(where: { $0.id == fixtureID }) else {
            throw ContractError.invalid("Contract fixture catalogue revision/ID mismatch")
        }
        let source = SourceDocument(key: .init(documentID: fixture.id, revision: 1), text: fixture.source,
                                    profile: .katex019)
        let registry = try RegistrySnapshot.firstSlice()
        func id(_ value: UInt32) -> NodeID { NodeID(rawValue: value) }
        func node(_ value: UInt32, _ kind: NotationKind, _ range: Range<Int>) throws -> NotationNode {
            try NotationNode(id: id(value), kind: kind, origin: .init(spans: [source.span(range)]))
        }
        func check(_ range: Range<Int>, _ expected: String) throws {
            guard try source.slice(source.span(range)) == expected else {
                throw ContractError.invalid("Catalogue source no longer matches the frozen notation fixture")
            }
        }
        let nodes: [NotationNode]
        switch fixtureID {
        case "g00-f03":
            try check(0..<6, "\\frac{"); try check(9..<15, "\\sqrt{")
            try check(6..<7, "1"); try check(15..<20, "1+x^2")
            try check(7..<9, "}{"); try check(20..<22, "}}")
            guard source.text.utf8.count == 22 else { throw ContractError.invalid("Changed fixture source") }
            nodes = try [
                node(0, .fraction(numerator: id(1), denominator: id(2), style: .inherited, bar: true), 0..<22),
                node(1, .group(id(3)), 5..<8),
                node(2, .group(id(4)), 8..<22),
                node(3, .atom(text: "1", role: .number, atomClass: .ordinary, variant: .normal), 6..<7),
                node(4, .radical(radicand: id(5), index: nil), 9..<21),
                node(5, .group(id(6)), 14..<21),
                node(6, .row([id(7), id(8), id(9)]), 15..<20),
                node(7, .atom(text: "1", role: .number, atomClass: .ordinary, variant: .normal), 15..<16),
                node(8, .atom(text: "+", role: .symbol, atomClass: .binary, variant: .normal), 16..<17),
                node(9, .scripts(base: id(10), lower: nil, upper: id(11), placement: .side), 17..<20),
                node(10, .atom(text: "x", role: .identifier, atomClass: .ordinary, variant: .italic), 17..<18),
                node(11, .atom(text: "2", role: .number, atomClass: .ordinary, variant: .normal), 19..<20)
            ]
        case "g00-f05":
            try check(0..<6, "\\sum_{"); try check(6..<14, "n=1}^{N}"); try check(14..<17, "a_n")
            guard source.text.utf8.count == 17 else { throw ContractError.invalid("Changed fixture source") }
            nodes = try [
                node(0, .row([id(1), id(10)]), 0..<17),
                node(1, .scripts(base: id(2), lower: id(3), upper: id(8), placement: .operatorDefault), 0..<14),
                node(2, .largeOperator(symbolID: "sum", text: "∑", limits: .display), 0..<4),
                node(3, .group(id(4)), 5..<10),
                node(4, .row([id(5), id(6), id(7)]), 6..<9),
                node(5, .atom(text: "n", role: .identifier, atomClass: .ordinary, variant: .italic), 6..<7),
                node(6, .atom(text: "=", role: .symbol, atomClass: .relation, variant: .normal), 7..<8),
                node(7, .atom(text: "1", role: .number, atomClass: .ordinary, variant: .normal), 8..<9),
                node(8, .group(id(9)), 11..<14),
                node(9, .atom(text: "N", role: .identifier, atomClass: .ordinary, variant: .italic), 12..<13),
                node(10, .scripts(base: id(11), lower: id(12), upper: nil, placement: .side), 14..<17),
                node(11, .atom(text: "a", role: .identifier, atomClass: .ordinary, variant: .italic), 14..<15),
                node(12, .atom(text: "n", role: .identifier, atomClass: .ordinary, variant: .italic), 16..<17)
            ]
        default: throw ContractError.invalid("Only g00-f03/g00-f05 have notation contract fixtures")
        }
        return try ValidatedNotationDocument(.init(sources: .init(primary: source), registry: registry.identity,
            mode: fixture.displayMode ? .display : .inline,
            producer: .manualContractFixture(id: fixtureID + ".notation.v1"), root: id(0), nodes: nodes))
    }

    package static func drawingResources() throws -> FontClosure {
        let font = try FontResource(id: .init(rawValue: "katex-0.19.0/Main-Regular"),
            binarySHA256: SHA256Digest("d0332f52868370fd83ae7fa46470f90c8f2eab2fcf12bc4f88080b340c95a830"),
            faceIndex: 0, postScriptName: "KaTeX_Main-Regular", glyphCount: 286, unitsPerEm: 1000)
        return try FontClosure(resolution: .pinnedContractFixture(id: "E00.glyph-rule.v1",
            pinSHA256: SHA256Digest("03ca575b3e495f0db334d2e6f420d47eb8443ae49a01ceb91b3404e1e5254d16")), fonts: [font])
    }

    /// Manually positioned 1, 2 and a rule. No parser or mathematical layout generated this specimen.
    package static func glyphRuleDisplayList() throws -> DisplayList {
        let resources = try drawingResources()
        func point(_ x: Double, _ y: Double) throws -> MathPoint {
            try MathPoint(x: DrawingPoints(x), y: DrawingPoints(y))
        }
        func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) throws -> MathRect {
            try MathRect(origin: point(x, y), width: DrawingPoints(width), height: DrawingPoints(height))
        }
        let font = resources.fonts[0].id
        let metrics = try FormulaMetrics(advance: DrawingPoints(40), ascent: DrawingPoints(28),
            descent: DrawingPoints(22), mathAxis: .zero, inkBounds: rect(0, -22, 40, 50))
        return try DisplayList(profile: .katex019, resources: resources, metrics: metrics,
            producer: .manualContractFixture(id: "E00.glyph-rule.v1"), operations: [
                .pushState,
                .glyphs(.init(font: font, pointSize: DrawingPoints(20), glyphs: [
                    .init(glyph: .init(rawValue: 20), position: point(14, 12)),
                    .init(glyph: .init(rawValue: 21), position: point(14, -20))
                ], node: nil)),
                .fillRule(rect(4, 0, 28, 0.8), node: nil),
                .popState
            ])
    }

    /// Synthetic radical-shaped filled path, baseline rule, negative overhang,
    /// clipping and translation exercise. These numbers are not KaTeX expectations.
    /// Source links identify the manual specimen, never a layout implementation.
    package static func radicalBaselineDisplayList() throws -> DisplayList {
        let notation = try notation(fixtureID: "g00-f03")
        let resources = try drawingResources()
        func point(_ x: Double, _ y: Double) throws -> MathPoint {
            try MathPoint(x: DrawingPoints(x), y: DrawingPoints(y))
        }
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) throws -> MathRect {
            try MathRect(origin: point(x, y), width: DrawingPoints(w), height: DrawingPoints(h))
        }
        return try DisplayList(profile: .katex019, resources: resources,
            metrics: FormulaMetrics(advance: DrawingPoints(32), ascent: DrawingPoints(25),
                descent: DrawingPoints(5), mathAxis: DrawingPoints(4), inkBounds: rect(-6, -5, 43, 30)),
            producer: .manualContractFixture(id: "W01.radical-baseline.v1"), operations: [
                .pushState,
                .clip(rect(-8, -7, 50, 36)),
                .transform(AffineTransform(a: 1, b: 0, c: 0, d: 1, translation: point(1, 0))),
                .fillPath([
                    .move(point(-6, 6)), .line(point(-3, 8)), .line(point(1, -4)),
                    .line(point(8, 23)), .line(point(35, 23)), .line(point(35, 24)),
                    .line(point(7, 24)), .line(point(1, 1)), .line(point(-2, 10)), .close
                ], node: NodeID(rawValue: 4)),
                .glyphs(.init(font: resources.fonts[0].id, pointSize: DrawingPoints(20), glyphs: [
                    .init(glyph: .init(rawValue: 20), position: point(13, 0))
                ], node: NodeID(rawValue: 3))),
                .fillRule(rect(-6, -0.25, 43, 0.5), node: nil),
                .popState
            ], knownNodes: Set(notation.draft.nodes.map(\.id)))
    }
}
