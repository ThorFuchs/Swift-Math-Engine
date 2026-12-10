import Foundation
import XCTest
import SwiftMathModel
@testable import SwiftMathFreeType

final class FreeTypeEngineTests: XCTestCase {
    private let samples = [#"\frac{x}{\sqrt{2}}+y^2"#, #"\sum_{n=1}^{\infty}\frac{1}{n^2}=\frac{\pi^2}{6}"#,
                           #"\text{Fläche } A=\pi r^2"#, #"\begin{pmatrix}a&b\\c&d\end{pmatrix}"#,
                           #"\def\f#1{\frac{#1}{2}}\f{x}"#, #"\left(\int_0^1 f(x)\,dx\right)"#]

    func testEveryBackendDrawsSVGPNGAndPDF() throws {
        let engine = try FreeTypeEngine()
        let directory = ProcessInfo.processInfo.environment["FREETYPE_OUTPUT"].map { URL(fileURLWithPath: $0) }
        for backend in [FreeTypeEngine.Backend.kaTeXFonts, .openType, .ibmPlex] {
            for (index, source) in samples.enumerated() {
                let results = try engine.render(source, mode: .display, backend: backend, outputs: [.svg, .png(pixelsPerPoint: 2), .pdf])
                let svg = String(decoding: results[0].data, as: UTF8.self)
                XCTAssertTrue(svg.hasPrefix("<svg xmlns=\"http://www.w3.org/2000/svg\""), "\(backend) \(source)")
                XCTAssertTrue(svg.contains("<path"), "\(backend) \(source)")
                XCTAssertEqual(Array(results[1].data.prefix(4)), [137, 80, 78, 71])
                XCTAssertEqual(String(decoding: results[2].data.prefix(5), as: UTF8.self), "%PDF-")
                XCTAssertGreaterThan(results[0].width, 0)
                if let directory {
                    for (result, ext) in zip(results, ["svg", "png", "pdf"]) {
                        try result.data.write(to: directory.appendingPathComponent("\(backend.rawValue)-\(index).\(ext)"))
                    }
                }
            }
        }
        try engine.close()
    }

    func testSourceFailureIsReportedAtTheSourceStage() throws {
        let engine = try FreeTypeEngine()
        XCTAssertThrowsError(try engine.render(#"x^"#, backend: .openType, outputs: [.svg])) { error in
            XCTAssertEqual((error as? FreeTypeEngine.Failure)?.stage, .source)
        }
    }
}
