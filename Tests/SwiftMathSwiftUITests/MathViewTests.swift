import XCTest
import SwiftUI
import SwiftMathSwiftUI

@MainActor final class MathViewTests: XCTestCase {
    func testDrawsOnEveryBackendAndReportsFailures() {
        for backend in [HeadlessBackend.kaTeXFonts, .openType, .ibmPlex] {
            XCTAssertNil(MathView(#"\frac{a}{b}+\text{ and } \sqrt{x}"#, mode: .display, backend: backend).renderingFailure)
            XCTAssertNil(MathView(#"\sum_{k=1}^n k^2"#, backend: backend, pointSize: 14).renderingFailure)
        }
        XCTAssertEqual(MathView(#"\frac{a"#).renderingFailure?.stage, .source)
    }

    func testHostsInAView() {
        let view = HStack(alignment: .firstTextBaseline) { Text("Area"); MathView(#"\pi r^2"#) }
        let renderer = ImageRenderer(content: view)
        XCTAssertNotNil(renderer.cgImage)
    }
}
