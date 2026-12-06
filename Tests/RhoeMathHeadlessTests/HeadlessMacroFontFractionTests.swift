import CoreGraphics
import Foundation
import ImageIO
import XCTest
import RhoeMathHeadless

final class HeadlessMacroFontFractionTests: XCTestCase {
    func testNestedFontAndFractionsProduceNativePDFAndPNG() throws {
        let engine = HeadlessEngine()
        for source in [#"\mathbf{\frac{x}{y}}z"#, #"x^\tfrac12y"#] {
            for backend in [HeadlessBackend.kaTeXFonts, .openType] {
                let pdf = try engine.render(.init(source: source, input: .sharedV15, output: .pdf(backend)))
                XCTAssertEqual(pdf.sourceDocument.text, source)
                XCTAssertFalse(try XCTUnwrap(pdf.nativeLayout).displayList.operations.isEmpty)
                let provider = try XCTUnwrap(CGDataProvider(data: pdf.data as CFData))
                XCTAssertEqual(try XCTUnwrap(CGPDFDocument(provider)).numberOfPages, 1)
                let png = try engine.render(.init(source: source, input: .sharedV15,
                                                  output: .png(backend, pixelsPerPoint: 2)))
                let imageSource = try XCTUnwrap(CGImageSourceCreateWithData(png.data as CFData, nil))
                let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
                XCTAssertGreaterThan(image.width, 0)
                XCTAssertGreaterThan(image.height, 0)
            }
        }
    }
}
