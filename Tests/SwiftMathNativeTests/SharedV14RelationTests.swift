import CoreGraphics
import Foundation
import XCTest
import SwiftMathNative
import SwiftMathModel

final class SharedV14RelationTests: XCTestCase {
    func testPinnedAuthoredRelationsAcrossBothNativeBackendsAndMathML() throws {
        let engine = HeadlessEngine()
        let cases: [(String, String)] = [(#"x\neq y"#, "≠"), (#"x\ne y"#, "≠"), ("x≠y", "≠"), (#"x\notin A"#, "∉"), ("x∉A", "∉")]
        for (source, expected) in cases {
            XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV13, output: .presentationMathML)), source)
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV14, output: .pdf(backend)))
                let node = try XCTUnwrap(live.compilation.inspection.draft.nodes.first { $0.negatedRelationIntent != nil }, source)
                XCTAssertTrue(live.compilation.inspection.trace.events.contains { event in
                    if case .directRelation(let id, _, _) = event { return id == node.id }; return false
                }, source)
                XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData))), source)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                XCTAssertTrue(markup.contains(expected), markup)
            }
        }
    }
    func testUserOverrideScopeAndUnsupportedGeneratedRelation() throws {
        let engine = HeadlessEngine()
        let local = try engine.executeShared(.init(source: #"{\def\neq{x}\neq}\neq"#, input: .sharedV14, output: .presentationMathML))
        let markup = String(decoding: local.result.data, as: UTF8.self)
        XCTAssertTrue(markup.contains("≠")); XCTAssertTrue(markup.contains(">x</mi>"))
        let noRelation = try engine.executeShared(.init(source: #"\def\neq{x}\neq"#, input: .sharedV14, output: .presentationMathML))
        XCTAssertFalse(String(decoding: noRelation.result.data, as: UTF8.self).contains("≠"))
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"\def\f{\neq}x\f y"#, input: .sharedV14, output: .presentationMathML)))
        // An alias or helper changed by the user must never be silently
        // replaced with the original pinned relation.
        for source in [#"\def\neq{x}\ne"#, #"\def\neq{x}≠"#,
                       #"\def\notin{x}∉"#, #"\def\not{x}\neq"#,
                       #"\def\in{x}\notin"#, #"\def={x}\neq"#,
                       #"\def/{x}\notin"#, #"\def1{x}\notin"#] {
            XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV14, output: .presentationMathML)), source)
        }
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"x\neq y"#, input: .sharedV14, output: .presentationMathML)))
    }
    func testPinnedExpansionAndSourceBudgets() throws {
        let engine = HeadlessEngine()
        let source = #"x\neq y"#
        XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV14, output: .presentationMathML, budgets: .init(expansionSteps: 1))))
        XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV14, output: .presentationMathML, budgets: .init(sourceBytes: source.utf8.count))))
        XCTAssertNoThrow(try engine.executeShared(.init(source: source, input: .sharedV14, output: .presentationMathML)))
    }
    func testInheritedV13SpacingAndAngle() throws {
        let engine = HeadlessEngine()
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let live = try engine.executeShared(.init(source: #"x\quad\langle a\rangle"#, input: .sharedV14, output: .pdf(backend)))
            XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData))))
            XCTAssertTrue(String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self).contains("mspace"))
        }
    }
}
