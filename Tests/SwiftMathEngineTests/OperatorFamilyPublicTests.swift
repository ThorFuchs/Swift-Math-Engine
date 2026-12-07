import XCTest
import SwiftMathEngine

final class OperatorFamilyPublicTests: XCTestCase {
    func testCompoundOperatorsRenderFromOneMacroCompilation() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\op{\argmax}"#, documentID: "caller.operator")])
        let source = #"\frac{\op_{i}}{\sqrt{\limsup_n x_n}}"#
        for mode in [MathMode.inline, .display] {
            options.mode = mode
            let compiled = try engine.compile(source, options: options)
            let markup = try engine.presentationMathML(compiled).markup
            XCTAssertTrue(markup.contains("<mfrac"))
            XCTAssertTrue(markup.contains("<msqrt"))
            XCTAssertTrue(markup.contains(source))
            XCTAssertFalse(markup.contains(#"\def\op"#))
            #if os(macOS) || os(Linux)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var layout = MathLayoutOptions(); layout.profile = profile
                let outputs = try engine.withLayout(compiled, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(outputs.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                XCTAssertTrue(String(decoding: outputs[0].data, as: UTF8.self).contains("<path"))
                XCTAssertFalse(outputs[0].fonts.isEmpty)
            }
            #endif
        }
    }

    func testUnsupportedAttachmentsAndReferenceLimitControlRemainTyped() throws {
        let engine = MathEngine()
        for source in [#"\sum\displaylimits_i"#] {
            XCTAssertThrowsError(try engine.compile(source), source) { error in
                guard let error = error as? MathCompilationError else { return XCTFail("Expected typed refusal") }
                XCTAssertFalse(error.diagnostics.isEmpty)
            }
        }
        XCTAssertNoThrow(try engine.compile(#"\sum\limits_i^n"#))
    }
    func testStackedAttachmentsRenderFromSharedLayout() throws {
        let engine = MathEngine()
        for source in [#"\overset{a}{=}x"#, #"\underset{i}{\sum}x"#, #"\stackrel{a}{=}x"#,
                       #"\def\S#1#2{\overset{#1}{#2}}\frac{\S{a}{=}}{x}z"#] {
            for mode in [MathMode.inline, .display] {
                var options = MathCompileOptions(); options.mode = mode
                let expression = try engine.compile(source, options: options)
                let output = try engine.presentationMathML(expression)
                XCTAssertTrue(output.markup.contains(source))
                #if os(macOS) || os(Linux)
                for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                    var layout = MathLayoutOptions(); layout.profile = profile
                    let rendered = try engine.withLayout(expression, options: layout, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                    XCTAssertEqual(rendered.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                    XCTAssertTrue(String(decoding: rendered[0].data, as: UTF8.self).contains("<path"))
                    XCTAssertTrue(rendered[2].data.starts(with: Array("%PDF".utf8)))
                    XCTAssertEqual(Array(rendered[1].data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
                    XCTAssertGreaterThan(rendered[0].width, 0)
                    XCTAssertGreaterThan(rendered[0].height, 0)
                    XCTAssertEqual(rendered[0].width, rendered[1].width)
                    XCTAssertEqual(rendered[0].height, rendered[2].height)
                    XCTAssertEqual(rendered[0].baseline, rendered[1].baseline)
                    XCTAssertFalse(rendered[0].fonts.isEmpty)
                }
                #endif
            }
        }
    }

    func testStackedLabelWidthAndCoreRefusal() throws {
        let engine = MathEngine()
        let short = try engine.compile(#"\overset{a}{=}"#)
        let long = try engine.compile(#"\overset{a+b+c+d}{=}"#)
        XCTAssertThrowsError(try engine.mathMLCore(short)) { error in
            guard let error = error as? MathOutputError else { return XCTFail("Expected typed Core refusal") }
            XCTAssertEqual(error.kind.rawValue, MathOutputError.Kind.unsupported.rawValue)
        }
        #if os(macOS) || os(Linux)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let a = try engine.withLayout(short, options: options, outputs: [.svg]) { $0[0] }
            let b = try engine.withLayout(long, options: options, outputs: [.svg]) { $0[0] }
            XCTAssertGreaterThan(b.width, a.width)
        }
        #endif
    }

    func testLabelledArrowsRenderInBothProfiles() throws {
        let engine = MathEngine()
        for source in [#"\xrightarrow{f}"#, #"A\xleftarrow[g]{a+b+c+d}B"#] {
            let expression = try engine.compile(source)
            let output = try engine.presentationMathML(expression)
            XCTAssertTrue(output.markup.contains("stretchy=\"true\""))
            #if os(macOS) || os(Linux)
            for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
                var options = MathLayoutOptions(); options.profile = profile
                let rendered = try engine.withLayout(expression, options: options, outputs: [.svg, .png(pixelsPerPoint: 1), .pdf]) { $0 }
                XCTAssertEqual(rendered.map(\.mediaType), ["image/svg+xml", "image/png", "application/pdf"])
                let svg = String(decoding: rendered[0].data, as: UTF8.self)
                XCTAssertGreaterThanOrEqual(svg.components(separatedBy: "<path").count - 1, 2, "Arrow geometry must be present in addition to the label")
                XCTAssertGreaterThanOrEqual(rendered[0].width, 1.469 * options.pointSize)
                XCTAssertGreaterThan(rendered[0].width, 0)
                XCTAssertGreaterThan(rendered[0].height, 0)
            }
            #endif
        }
        let short = try engine.compile(#"\xrightarrow{x}"#)
        let long = try engine.compile(#"\xrightarrow{x+y+z+w+u+v}"#)
        #if os(macOS) || os(Linux)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let a = try engine.withLayout(short, options: options, outputs: [.svg]) { $0[0] }
            let b = try engine.withLayout(long, options: options, outputs: [.svg]) { $0[0] }
            XCTAssertGreaterThan(b.width, a.width)
        }
        #endif
        XCTAssertThrowsError(try engine.mathMLCore(short))
        XCTAssertThrowsError(try engine.compile(#"A\xrightarrow"#))
        XCTAssertNoThrow(try engine.compile(#"A\xrightarrow{f}B"#))
    }

}
