import CoreGraphics
import Foundation
import XCTest
import SwiftMathNative
import SwiftMathModel

final class SharedV13SpacingTests: XCTestCase {
    func testSpacingAcrossLiveSharedOutputsAndFrozenSelection() throws {
        let engine = HeadlessEngine()
        let sources = [#"x\,y"#, #"x\thinspace y"#, #"x\:y"#, #"x\>y"#, #"x\medspace y"#, #"x\;y"#, #"x\thickspace y"#, #"x\enspace y"#, #"x\enskip y"#, #"x\quad y"#, #"x\qquad y"#, #"\def\s{\quad}x\s y"#]
        for source in sources {
            if source == #"x\quad y"# || source == #"x\thinspace y"# {
                XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV12, output: .presentationMathML)), source)
            }
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV13, output: .pdf(backend)))
                let node = try XCTUnwrap(live.compilation.inspection.draft.nodes.first { $0.spaceIntent != nil }, source)
                if source.hasPrefix(#"\def"#) {
                    XCTAssertTrue(live.compilation.inspection.trace.generated.contains { $0.spelling == #"\quad"# }, source)
                }
                XCTAssertTrue(node.origin.spans.allSatisfy { (try? live.result.sourceDocument.validate($0)) != nil }, source)
                XCTAssertTrue(live.compilation.inspection.trace.events.contains { event in
                    if case .directSpace(let id, _, _) = event { return id == node.id }; return false
                }, source)
                let provider = try XCTUnwrap(CGDataProvider(data: live.result.data as CFData))
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(provider)).numberOfPages, 1, source)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                XCTAssertTrue(markup.contains("mspace"), markup)
            }
        }
    }
    func testPositiveSpacingChangesBothNativeAdvancesAndRecovery() throws {
        let engine = HeadlessEngine()
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let plain = try engine.executeShared(.init(source: "xy", input: .sharedV13, output: .pdf(backend)))
            let spaced = try engine.executeShared(.init(source: #"x\quad y"#, input: .sharedV13, output: .pdf(backend)))
            XCTAssertGreaterThan(try XCTUnwrap(spaced.result.nativeLayout).displayList.metrics.advance.value,
                                 try XCTUnwrap(plain.result.nativeLayout).displayList.metrics.advance.value)
        }
        XCTAssertThrowsError(try engine.executeShared(.init(source: #"x\!y"#, input: .sharedV13, output: .presentationMathML)))
        XCTAssertNoThrow(try engine.executeShared(.init(source: #"x\quad y"#, input: .sharedV13, output: .presentationMathML)))
    }
    func testOperatorAndUnderbraceReplayedAcrossOutputs() throws {
        let engine = HeadlessEngine()
        for source in [#"\def\f{\sum_{i}}\f"#, #"\underbrace{x_1+\cdots+x_n}_{S}"#] {
            XCTAssertThrowsError(try engine.executeShared(.init(source: source, input: .sharedV12, output: .pdf(.openType))), source)
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV13, output: .pdf(backend)))
                XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData))), source)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                XCTAssertTrue(markup.contains("<math"), markup)
            }
        }
    }

    func testV13PreservesPriorStyledUnicodeResource() throws {
        let engine = HeadlessEngine()
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let live = try engine.executeShared(.init(source: #"\textbf{Åç}"#, input: .sharedV13, output: .pdf(backend)))
            XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData))))
            let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
            XCTAssertTrue(markup.contains("Å")); XCTAssertTrue(markup.contains("ç"))
        }
    }

    func testPriorLabSpacingCasesInDisplayMode() throws {
        let engine = HeadlessEngine()
        for source in [#"x=1\quad\text{for }n>0"#, #"n>0\quad\text{and}\quad x\in A"#] {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV13, mode: .display, output: .pdf(backend)))
                XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData))), source)
                XCTAssertTrue(String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self).contains("mspace"), source)
            }
        }
    }

    func testOrdinaryAngleDelimitersAcrossOutputs() throws {
        let engine = HeadlessEngine()
        let cases = [#"\langle a+b\rangle+(x_i)+[y^2]+|z|"#, "⟨a⟩"]
        for source in cases {
            // Since WP6 the ordinary delimiters draw with KaTeX fonts in every selection, sharedV12 included.
            XCTAssertNoThrow(try engine.executeShared(.init(source: source, input: .sharedV12, mode: .display, output: .pdf(.kaTeXFonts))), source)
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let live = try engine.executeShared(.init(source: source, input: .sharedV13, mode: .display, output: .pdf(backend)))
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: live.result.data as CFData)))).numberOfPages, 1, source)
                let markup = String(decoding: try engine.exportSharedPresentation(live).data, as: UTF8.self)
                XCTAssertTrue(markup.contains("⟨"), markup)
                XCTAssertTrue(markup.contains("⟩"), markup)
            }
        }
    }

}
