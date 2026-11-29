import CoreGraphics
import Foundation
import XCTest
import RhoeMathHeadless
import RhoeMathModel

final class SharedV15GeneratedRelationTests: XCTestCase {
    func testGeneratedRelationsAcrossBothNativeBackendsAndMathML() throws {
        let engine = HeadlessEngine()
        let cases: [(String, String)] = [
            (#"\def\f{\neq}x\f y"#, "≠"),
            (#"\def\f{\notin}x\f A"#, "∉"),
            (#"\def\f{\ne}x\f y"#, "≠"),
            (#"\def\f{≠}x\f y"#, "≠"),
            (#"\def\f{∉}x\f A"#, "∉"),
            (#"\def\f{\neq}\def\g{\f}x\g y"#, "≠"),
            (#"\def\f#1{#1}x\f{\notin}A"#, "∉")
        ]
        for (source, logical) in cases {
            XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV14, output: .presentationMathML)))
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let execution = try engine.executeShared(.init(source: source, input: .sharedV15, output: .pdf(backend)))
                let inspection = execution.compilation.inspection
                let node = try XCTUnwrap(inspection.draft.nodes.first { $0.negatedRelationIntent != nil }, source)
                let provenance = try XCTUnwrap(node.origin.expansions.first?.generatedRelation, source)
                XCTAssertEqual(provenance.contributors, node.origin.spans)
                XCTAssertTrue(inspection.trace.generated.contains { $0.id == provenance.tokenID && $0.eventIndex == provenance.eventIndex }, source)
                XCTAssertTrue(inspection.trace.events.contains { event in
                    if case .directRelation(let id, let token, _) = event { return id == node.id && token == provenance.tokenID }
                    return false
                }, source)
                XCTAssertThrowsError(try inspection.draft.sources.validate(node.origin)) // inspection data does not confer authority
                XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: execution.result.data as CFData))), source)
                XCTAssertTrue(String(decoding: try engine.exportSharedPresentation(execution).data, as: UTF8.self).contains(logical), source)
            }
        }
    }

    func testInheritedScopeBudgetsAndRecovery() throws {
        let engine = HeadlessEngine()
        let source = #"\def\f{\neq}x\f y"#
        XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV15, output: .presentationMathML, budgets: .init(expansionSteps: 1))))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\def\not{x}\def\f{\neq}\f"#, input: .sharedV15, output: .presentationMathML)))
        let recovered = try engine.executeShared(.init(source: source, input: .sharedV15, output: .presentationMathML))
        XCTAssertTrue(String(decoding: recovered.result.data, as: UTF8.self).contains("≠"))
        let scoped = try engine.executeShared(.init(source: #"{\def\neq{x}\neq}\neq"#, input: .sharedV15, output: .presentationMathML))
        let markup = String(decoding: scoped.result.data, as: UTF8.self)
        XCTAssertTrue(markup.contains(">x</mi>") && markup.contains("≠"))
    }
}
