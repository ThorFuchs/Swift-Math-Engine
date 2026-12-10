import Foundation
import CoreText
import XCTest
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathFixtureKit
import SwiftMathFontData
import SwiftMathAppleFonts
import SwiftMathLayout
import SwiftMathEngine

enum C07Support {
    struct Reference: Decodable {
        let manifestSHA256: String
        let records: [Expected]
    }
    struct Expected: Codable {
        let input, family, face: String
        let declaration: SymbolDeclaration
        let scalar: UInt32
        let tuple: [Double]
        let glyph: UInt16
        let fontSHA256: String
        let hmtxAdvanceEm: Double
        let headerInkXYWHEm, tightInkXYWHEm: [Double]
    }
    static func reference(_ name: String = "symbols-main") throws -> Reference {
        try JSONDecoder().decode(Reference.self, from: Data(contentsOf: C04Support.repository.appendingPathComponent(
            "Coordination/W01/Outbox/C/C07/Reference/" + name + ".json")))
    }
    static func manual(_ expected: Expected, registry: RegistryIdentity, mode: MathMode) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "C07.fixed.atom", revision: 1), text: expected.input, profile: .katex019)
        let d = expected.declaration
        let node = NotationNode(id: .init(rawValue: 907), kind: .atom(text: d.text, role: d.role, atomClass: d.atomClass,
            variant: d.variant), origin: .init(spans: [try source.span(0..<source.text.utf8.count)]),
            compatibilityFace: d.compatibilityFace, coreText: d.coreText)
        return try .init(.init(sources: .init(primary: source), registry: registry, mode: mode,
            producer: .manualContractFixture(id: "C07.fixed.A-E-exact-tuple"), root: node.id, nodes: [node],
            atomContractRevision: SymbolAtomContract.revision))
    }
    static func layout(_ notation: ValidatedNotationDocument, owner: KaTeXFontProvider, size: Double) throws -> LayoutResult {
        let request = try LayoutRequest(notation: notation, profile: owner.context.layoutProfile,
            nominalSize: DrawingPoints(size), resources: owner.closure)
        guard case .laidOut(let result) = try KaTeXLayout(metrics: owner.metrics).layout(request) else {
            throw ContractError.invalid("C07 explicit layout unavailable")
        }
        XCTAssertEqual(result.request, request)
        XCTAssertEqual(result.displayList.producer, .layoutEngine(revision: KaTeXLayout.symbolsRevision))
        XCTAssertEqual(result.displayList.profile, .rhoeTeXQualityV1)
        XCTAssertEqual(result.displayList.resources, owner.closure)
        XCTAssertEqual(Set(result.displayList.knownNodes), Set(notation.draft.nodes.map(\.id)))
        return result
    }
    static func write<T: Encodable>(_ value: T, _ name: String) throws {
        guard let path = ProcessInfo.processInfo.environment["RHOE_C07_EVIDENCE_DIR"] else { return }
        let out = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try InspectionEncoding.encode(value).write(to: out.appendingPathComponent(name))
    }
}

final class SymbolLayoutTests: XCTestCase {
    struct Observation: Encodable {
        let kind = "fixed exact A/E tuple notation; source/Core/draw not executed in this check"
        let expected: C07Support.Expected
        let preparation: ResourcePreparationOutcome
        let layout: LayoutResult
        let fontUse: NativeFontUseEvidence
        let creatingPhysicalThread: UInt64
    }
    struct Unprepared: Encodable {
        let kind = "explicit unresolved pinned resource mismatch; no layout/draw success"
        let expected: C07Support.Expected
        let outcome: NativeOutcome
    }
    private func audit(context: KaTeXPreparationContext, registry: RegistrySnapshot, reference: C07Support.Reference, count: Int, name: String) throws {
        XCTAssertEqual(registry.identity.digest.hex, reference.manifestSHA256)
        XCTAssertEqual(reference.records.count, count)
        let owner = try KaTeXFontProvider(context: context); defer { try? owner.close() }
        let thread = try C04Support.thread()
        XCTAssertEqual(owner.closure.fonts.count, 8)
        XCTAssertEqual(owner.producerRevision, KaTeXFontProvider.symbolsRevision)
        XCTAssertEqual(owner.metrics.producerRevision, KaTeXMetrics.symbolsRevision)
        let prep = try owner.prepare(.init(profile: .rhoeTeXQualityV1, resources: owner.closure))
        guard case .prepared(let receipt) = prep else { return XCTFail("New profile preparation missing") }
        XCTAssertEqual(receipt.providerRevision, KaTeXFontProvider.symbolsRevision)
        var observations: [Observation] = []
        var gaps: [Unprepared] = []
        for expected in reference.records {
            let d = expected.declaration, face = try XCTUnwrap(KaTeXFace(rawValue: expected.face))
            let m = try XCTUnwrap(KaTeXMetrics.character(expected.scalar, face: face))
            XCTAssertEqual([m.depth, m.height, m.italic, m.skew, m.advance], expected.tuple)
            if let reason = KaTeXMetrics.preparationGap(scalar: expected.scalar, face: face, context: context) {
                XCTAssertEqual(expected.scalar, 0x00b0); XCTAssertEqual(face,.main)
                XCTAssertEqual(expected.hmtxAdvanceEm,0.5); XCTAssertEqual(m.advance,0.75)
                XCTAssertNil(owner.metrics.glyph(expected.scalar,face:face))
                for mode in [MathMode.inline,.display] { for size in [20.0,40.0] {
                    let notation = try C07Support.manual(expected,registry:registry.identity,mode:mode)
                    let outcome = try KaTeXLayout(metrics:owner.metrics).layout(.init(notation:notation,profile:context.layoutProfile,
                        nominalSize:DrawingPoints(size),resources:owner.closure))
                    guard case .unsupported(let diagnostics) = outcome else { return XCTFail("Pinned mismatch became a success") }
                    XCTAssertEqual(diagnostics.first?.message,reason)
                    gaps.append(.init(expected:expected,outcome:outcome))
                }}
                continue
            }
            let prepared = try XCTUnwrap(owner.metrics.glyph(expected.scalar, face: face))
            XCTAssertEqual(prepared.glyph.rawValue, expected.glyph)
            for size in [20.0, 40.0] {
                var glyph = CGGlyph(0), advance = CGSize.zero, ink = CGRect.zero
                let use = try owner.withVerifiedFont(face.fontID, pointSize: DrawingPoints(size)) { font in
                    var scalar = UniChar(expected.scalar)
                    XCTAssertTrue(CTFontGetGlyphsForCharacters(font, &scalar, &glyph, 1))
                    CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
                    ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1)
                }
                XCTAssertEqual(glyph, expected.glyph)
                XCTAssertEqual(advance.width/size, expected.hmtxAdvanceEm, accuracy: 1e-10)
                XCTAssertEqual(use.resource.binarySHA256.hex, expected.fontSHA256)
                let bounds = [ink.minX/size, ink.minY/size, ink.width/size, ink.height/size]
                for (actual, expected) in zip(bounds, expected.headerInkXYWHEm) {
                    XCTAssertEqual(actual, expected, accuracy: 1e-10)
                }
                for mode in [MathMode.inline, .display] {
                    let notation = try C07Support.manual(expected, registry: registry.identity, mode: mode)
                    let result = try C07Support.layout(notation, owner: owner, size: size)
                    XCTAssertEqual(notation.schemaVersion, 3)
                    XCTAssertEqual(result.displayList.metrics.advance.value, (m.advance+m.italic)*size, accuracy: 1e-10)
                    let run = try C04Support.glyph(notation.draft.root, in: result)
                    XCTAssertEqual(run.glyphs.map(\.glyph.rawValue), [expected.glyph])
                    XCTAssertEqual(run.font, face.fontID)
                    XCTAssertEqual(run.pointSize.value, size)
                    XCTAssertEqual(run.glyphs[0].position.x.value, 0)
                    XCTAssertEqual(run.glyphs[0].position.y.value, 0)
                    guard case .atom(let text, let role, let atom, let variant) = notation.draft.nodes[0].kind else {
                        return XCTFail("Lost exact tuple")
                    }
                    XCTAssertTrue(text.utf8.elementsEqual(d.text.utf8)); XCTAssertEqual(role, d.role)
                    XCTAssertEqual(atom, d.atomClass); XCTAssertEqual(variant, d.variant)
                    XCTAssertEqual(try C04Support.thread(), thread)
                    observations.append(.init(expected: expected, preparation: prep, layout: result,
                        fontUse: .init(resource: use.resource, pointSize: use.pointSize, providerRevision: use.providerRevision),
                        creatingPhysicalThread: thread))
                }
            }
        }
        XCTAssertEqual(observations.count+gaps.count, count*4)
        XCTAssertEqual(gaps.count,context == .symbolsAll ? 8 : 0)
        try C07Support.write(observations, "fixed-"+name+"-"+String(count*4)+".json")
        try C07Support.write(gaps,"fixed-"+name+"-unprepared.json")
    }



    private func fixedRow(_ classes: [AtomClass], registry: RegistryIdentity, mode: MathMode,
                          scripted: Bool, grouped: Bool = false) throws -> ValidatedNotationDocument {
        let source = SourceDocument(key: .init(documentID: "C07.fixed.spacing", revision: 1), text: "A", profile: .katex019)
        let origin = NotationOrigin(spans: [try source.span(0..<1)])
        var nodes: [NotationNode] = [], ids: [NodeID] = []
        for (i, cls) in classes.enumerated() {
            let id = NodeID(rawValue: UInt32(800+i*13))
            nodes.append(.init(id: id, kind: .atom(text: "A", role: .identifier, atomClass: cls, variant: .normal), origin: origin))
            if grouped && i == 1 {
                let group = NodeID(rawValue: 72)
                nodes.append(.init(id: group, kind: .group(id), origin: origin)); ids.append(group)
            } else { ids.append(id) }
        }
        let row = NodeID(rawValue: 41)
        nodes.append(.init(id: row, kind: .row(ids), origin: origin))
        var root = row
        if scripted {
            let base = NodeID(rawValue: 303); root = .init(rawValue: 17)
            nodes.append(.init(id: base, kind: .atom(text: "A", role: .identifier, atomClass: .ordinary, variant: .normal), origin: origin))
            nodes.append(.init(id: root, kind: .scripts(base: base, lower: nil, upper: row, placement: .side), origin: origin))
        }
        return try .init(.init(sources: .init(primary: source), registry: registry, mode: mode,
            producer: .manualContractFixture(id: "C07.fixed.class-rule-control"), root: root, nodes: nodes.reversed(),
            atomContractRevision: SymbolAtomContract.revision))
    }
}
