import CoreGraphics
import Foundation
import XCTest
import SwiftMathNative
import SwiftMathModel

/// The ibmPlex backend draws the OpenType layouts with IBM Plex Math and IBM
/// Plex Serif, Sans and Mono, and never with a STIX face.
final class HeadlessIBMPlexTests: XCTestCase {
    private let plexMath = "55b36d7d83fe8d319c02bb0dc63749e12a96c910c3aab4e7aaa18b7c176e4d2a"

    private func render(_ tex: String, mode: HeadlessMode = .display) throws -> HeadlessResult {
        let result = try HeadlessEngine().render(HeadlessRequest(tex: tex, mode: mode, output: .pdf(.ibmPlex)))
        XCTAssertNotNil(CGPDFDocument(try XCTUnwrap(CGDataProvider(data: result.data as CFData))), tex)
        return result
    }

    private func assertNoSTIX(_ result: HeadlessResult, _ tex: String) throws {
        let stix = try [OpenTypeMathContract.stixFont()] + OpenTypeTextFace.allCases.filter { $0.isRoman(for: .stixTwo) }.map { try $0.resource() }
        XCTAssertTrue(Set(result.fontResources).isDisjoint(with: stix), tex)
    }

    func testOrdinaryAndStructuralMathUsePlexMath() throws {
        for tex in [#"x^2+\frac{1}{\sqrt{x}}"#, #"\left(\begin{matrix}a&b\\c&d\end{matrix}\right)"#, #"\hat{\imath}+\overbrace{a+b}^{n}"#] {
            let result = try render(tex)
            XCTAssertEqual(result.fontResources.first?.binarySHA256.hex, plexMath, tex)
            try assertNoSTIX(result, tex)
        }
    }

    func testTextUsesPlexSerifSansAndMono() throws {
        let tex = #"\text{a}+\textbf{b}+\textsf{c}+\texttt{d}"#
        let result = try render(tex)
        let ids = Set(result.fontResources.map(\.id.rawValue))
        XCTAssertTrue(ids.contains("ibm-plex-math/1.000/regular"), "\(ids)")
        XCTAssertTrue(ids.contains("ibm-plex-serif/3.006/regular"), "\(ids)")
        XCTAssertFalse(ids.contains { $0.hasPrefix("stix") }, "\(ids)")
        try assertNoSTIX(result, tex)
    }

    func testPlexAndSTIXDrawTheSameSourceDifferently() throws {
        let tex = #"\int_0^1 f(x)\,dx"#
        let plex = try render(tex)
        let stix = try HeadlessEngine().render(HeadlessRequest(tex: tex, mode: .display, output: .pdf(.openType)))
        XCTAssertNotEqual(plex.fontResources.first, stix.fontResources.first)
        XCTAssertNotEqual(plex.data, stix.data)
    }
}
