import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import XCTest
import RhoeMathHeadless
import RhoeMathModel

private final class SVGGlyphInspector: NSObject, XMLParserDelegate {
    var counts: [String: Int] = [:]
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        guard elementName == "path", let id = attributes["data-font-id"],
              let hash = attributes["data-font-sha256"], let glyph = attributes["data-glyph"] else { return }
        counts["\(id)|\(hash)|\(glyph)", default: 0] += 1
    }
}

final class SVGSharedGeometryTests: XCTestCase {
    func testSVGAndNativeOutputsShareExactDisplayList() throws {
        let engine = HeadlessEngine()
        for backend in [HeadlessBackend.kaTeXFonts, .openType] {
            let request = HeadlessRequest(source: #"\frac{x}{\sqrt{2}}+y^2"#, input: .sharedV15, output: .pdf(backend))
            let compilation = try engine.executeShared(request).compilation
            let results = try engine.renderSharedCompilation(compilation, request: request,
                outputs: [.svg(backend), .pdf(backend), .png(backend, pixelsPerPoint: 2)])
            XCTAssertEqual(results.map(\.mediaType), ["image/svg+xml", "application/pdf", "image/png"])
            let list = try XCTUnwrap(results[0].nativeLayout?.displayList)
            XCTAssertEqual(list, results[1].nativeLayout?.displayList)
            XCTAssertEqual(list, results[2].nativeLayout?.displayList)
            XCTAssertEqual(results[0].metrics, results[1].metrics)
            if let directory = ProcessInfo.processInfo.environment["SM06_SVG_EXAMPLE_DIR"] {
                let root = URL(fileURLWithPath: directory)
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                for (index, suffix) in ["svg", "pdf", "png"].enumerated() {
                    try results[index].data.write(to: root.appendingPathComponent("\(backend.rawValue).\(suffix)"))
                }
            }
            let inspector = SVGGlyphInspector()
            let parser = XMLParser(data: results[0].data); parser.delegate = inspector
            XCTAssertTrue(parser.parse())
            var expected: [String: Int] = [:]
            for operation in list.operations {
                if case .glyphs(let run) = operation {
                    let font = try XCTUnwrap(list.resources.fonts.first { $0.id == run.font })
                    for glyph in run.glyphs {
                        expected["\(font.id.rawValue)|\(font.binarySHA256.hex)|\(glyph.glyph.rawValue)", default: 0] += 1
                    }
                }
            }
            XCTAssertEqual(inspector.counts, expected)
        }
    }
}
