import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import XCTest
import SwiftMathEngine

#if os(macOS) || os(Linux)
private final class SVGRootInspector: NSObject, XMLParserDelegate {
    var root: [String: String]?
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if root == nil && elementName == "svg" { root = attributes }
    }
}
final class SVGPublicTests: XCTestCase {
    #if os(macOS)
    func testSharedLayoutExportsStandaloneSVGAlongsidePDFAndPNG() throws {
        let engine = MathEngine()
        let expression = try engine.compile(#"\frac{x}{\sqrt{2}}+y^2"#)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let artifacts = try engine.withLayout(expression, options: options, outputs: [.svg, .pdf, .png(pixelsPerPoint: 2)]) { $0 }
            XCTAssertEqual(artifacts.map(\.mediaType), ["image/svg+xml", "application/pdf", "image/png"])
            XCTAssertTrue(artifacts[1].data.starts(with: Array("%PDF".utf8)))
            XCTAssertEqual(Array(artifacts[2].data.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
            XCTAssertEqual(artifacts[0].width, artifacts[1].width)
            XCTAssertEqual(artifacts[0].height, artifacts[2].height)
            XCTAssertEqual(artifacts[0].baseline, artifacts[1].baseline)
            XCTAssertEqual(artifacts[0].fonts, artifacts[1].fonts)
            XCTAssertEqual(artifacts[0].fonts, artifacts[2].fonts)
            let svg = try XCTUnwrap(String(data: artifacts[0].data, encoding: .utf8))
            XCTAssertTrue(svg.contains("<svg xmlns=\"http://www.w3.org/2000/svg\""))
            XCTAssertTrue(svg.contains("viewBox=\"0 0 "))
            XCTAssertTrue(svg.contains("<path"))
            XCTAssertFalse(svg.contains("<text"))
            XCTAssertFalse(svg.contains("<image"))
            XCTAssertFalse(svg.contains("href="))
            XCTAssertEqual(try engine.svg(expression, options: options), svg)
            let parser = XMLParser(data: artifacts[0].data), inspector = SVGRootInspector()
            parser.delegate = inspector
            XCTAssertTrue(parser.parse(), "\(String(describing: parser.parserError))")
            let root = try XCTUnwrap(inspector.root)
            XCTAssertEqual(Double(try XCTUnwrap(root["width"])), artifacts[0].width)
            XCTAssertEqual(Double(try XCTUnwrap(root["height"])), artifacts[0].height)
            XCTAssertEqual(Double(try XCTUnwrap(root["data-baseline-y"])), artifacts[0].baseline)
            XCTAssertEqual(root["viewBox"], "0 0 \(artifacts[0].width) \(artifacts[0].height)")
        }
    }

    #endif

    func testMathematicalShapesAndColorOnBothProfiles() throws {
        let engine = MathEngine()
        let inputs = ["x+1", #"\frac{1}{\frac{x}{y}}"#, #"\sqrt{x}"#, #"x_i^2"#,
                      #"\sum_{i=1}^{n} x_i"#, #"\left(\frac{x}{y}\right)"#, #"\widehat{x}"#]
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            options.foreground = .init(red: 0.25, green: 0.5, blue: 0.75, alpha: 0.5)
            for source in inputs {
                let svg = try engine.svg(engine.compile(source), options: options)
                XCTAssertTrue(svg.contains("<path"), "\(profile): \(source)")
                XCTAssertTrue(svg.contains("fill=\"rgb(25.0%,50.0%,75.0%)\" fill-opacity=\"0.5\""))
                XCTAssertTrue(XMLParser(data: Data(svg.utf8)).parse(), source)
            }
        }
        var invalid = MathLayoutOptions(); invalid.foreground = .init(red: .nan, green: 0, blue: 0)
        XCTAssertThrowsError(try engine.svg(engine.compile("x"), options: invalid))
        let empty = try engine.svg(engine.compile(""))
        XCTAssertTrue(empty.contains("<svg")); XCTAssertFalse(empty.contains("<path"))
        #if os(macOS)
        let whitespace = try engine.svg(engine.compile(#"\text{ }"#))
        XCTAssertTrue(XMLParser(data: Data(whitespace.utf8)).parse())
        #else
        XCTAssertThrowsError(try engine.svg(engine.compile(#"\text{ }"#)))
        #endif
        var noPadding = MathLayoutOptions(); noPadding.padding = 0
        XCTAssertThrowsError(try engine.svg(engine.compile(""), options: noPadding))
    }

    func testSVGViewportIdentityAndScopedCallback() throws {
        enum CallbackFailure: Error { case expected }
        let engine = MathEngine()
        let expression = try engine.compile(#"\frac{x}{\sqrt{2}}"#)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var options = MathLayoutOptions(); options.profile = profile
            let artifacts = try engine.withLayout(expression, options: options, outputs: [.svg, .svg]) { $0 }
            XCTAssertEqual(artifacts[0].data, artifacts[1].data)
            XCTAssertEqual(artifacts[0].fonts, artifacts[1].fonts)
            XCTAssertFalse(artifacts[0].fonts.isEmpty)
            let parser = XMLParser(data: artifacts[0].data), inspector = SVGRootInspector()
            parser.delegate = inspector
            XCTAssertTrue(parser.parse())
            let root = try XCTUnwrap(inspector.root)
            XCTAssertEqual(Double(try XCTUnwrap(root["width"])), artifacts[0].width)
            XCTAssertEqual(Double(try XCTUnwrap(root["height"])), artifacts[0].height)
            XCTAssertEqual(Double(try XCTUnwrap(root["data-baseline-y"])), artifacts[0].baseline)
            XCTAssertEqual(root["viewBox"], "0 0 \(artifacts[0].width) \(artifacts[0].height)")
            XCTAssertThrowsError(try engine.withLayout(expression, options: options, outputs: [.svg]) { _ in
                throw CallbackFailure.expected
            }) { XCTAssertTrue($0 is CallbackFailure) }
        }
        #if os(Linux)
        XCTAssertThrowsError(try engine.pdf(expression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unavailable)
        }
        XCTAssertThrowsError(try engine.png(expression)) { error in
            XCTAssertEqual((error as? MathOutputError)?.kind, .unavailable)
        }
        #endif
    }

    func testCallerMacroAndMalformedInput() throws {
        let engine = MathEngine()
        var options = MathCompileOptions()
        options.macroSet = MathMacroSet([.init(source: #"\def\half#1{\frac{#1}{2}}"#, documentID: "caller")])
        let expression = try engine.compile(#"\half{x}"#, options: options)
        for profile in [MathLayoutProfile.kaTeXCompatible, .openTypeMath] {
            var layout = MathLayoutOptions(); layout.profile = profile
            XCTAssertTrue(try engine.svg(expression, options: layout).contains("<path"))
        }
        XCTAssertThrowsError(try engine.compile(#"\frac{x}"#)) { XCTAssertTrue($0 is MathCompilationError) }
    }
}
#endif
