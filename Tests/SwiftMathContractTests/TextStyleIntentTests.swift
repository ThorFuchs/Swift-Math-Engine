import XCTest
import Foundation
import SwiftMathModel
import SwiftMathCatalog

final class TextStyleIntentTests: XCTestCase {
    func testNotationWithoutTextKeepsItsWireShapeAndTextRoundTrips() throws {
        let source = SourceDocument(key: .init(documentID: "text-old-route", revision: 1),
                                    text: "x", profile: .katex019)
        let span = try source.span(0..<1)
        let id = NodeID(rawValue: 0)
        let origin = NotationOrigin(spans: [span])
        let plain = NotationNode(id: id, kind: .atom(text: "x", role: .identifier,
                                  atomClass: .ordinary, variant: .italic), origin: origin)
        let textNode = NotationNode(id: id, kind: plain.kind, origin: origin,
                                  textIntent: .leaf(kind: .ordinary, authoredSpan: span, logicalText: "x"))
        func draft(_ node: NotationNode) throws -> NotationDraft {
            .init(sources: .init(primary: source), registry: try RegistrySnapshot.firstSlice().identity,
                  mode: .inline, producer: .manualContractFixture(id: "old-route-control"),
                  root: id, nodes: [node])
        }
        let old = try ValidatedNotationDocument(draft(plain))
        let bytes = try InspectionEncoding.encode(old)
        XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains("textIntent"))
        XCTAssertEqual(try JSONDecoder().decode(ValidatedNotationDocument.self, from: bytes), old)
        // Text is part of the one grammar: a text intent is ordinary notation.
        let text = try ValidatedNotationDocument(draft(textNode))
        XCTAssertEqual(try JSONDecoder().decode(ValidatedNotationDocument.self, from: InspectionEncoding.encode(text)), text)
    }

    func testPinnedTextCommandsAndIndependentNestedAxes() {
        XCTAssertEqual(Set(TextStyleCommand.allCases.map(\.rawValue)), Set([
            "\\text", "\\textrm", "\\textsf", "\\texttt", "\\textnormal",
            "\\textbf", "\\textmd", "\\textit", "\\textup", "\\emph"
        ]))
        let outer = TextStyleIntent(family: .sans, weight: .bold, shape: .italic,
                                    inheritedMathFont: .roman)
        XCTAssertEqual(outer.applying(.text), outer)
        let normal = outer.applying(.normal)
        XCTAssertEqual(normal.family, .roman)
        XCTAssertEqual(normal.weight, .bold)
        XCTAssertEqual(normal.shape, .italic)
        XCTAssertNil(normal.inheritedMathFont)
        let inner = normal.applying(.emphasis)
        XCTAssertEqual(inner.shape, .upright)
        XCTAssertEqual(inner.applying(.emphasis).shape, .italic)
        XCTAssertEqual(normal.shape, .italic) // nested options never mutate the owner
    }

    func testExplicitWeightAndShapeDoNotResetTheOtherAxes() {
        let inherited = TextStyleIntent(family: .monospace, weight: .bold, shape: .italic,
                                         inheritedMathFont: .roman)
        let result = inherited.applying(.medium).applying(.upright)
        XCTAssertEqual(result.family, .monospace)
        XCTAssertEqual(result.weight, .medium)
        XCTAssertEqual(result.shape, .upright)
        XCTAssertNil(result.inheritedMathFont)
        XCTAssertEqual(inherited.applying(.emphasis).shape, .upright)
        XCTAssertEqual(TextStyleIntent().applying(.emphasis).shape, .italic)
    }
}
