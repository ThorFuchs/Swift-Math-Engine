import Foundation
import XCTest
@testable import SwiftMathTeX

final class KaTeX0191DotsTests: XCTestCase {
    private struct Fixture: Decodable {
        struct Case: Decodable {
            let id, source, command: String
            let expandedNext, family, future: String?
            let pieces: [String]
        }
        let distributionSHA256: String
        let cases: [Case]
    }

    func testSelectedResolutionAgainstPinnedActualParseTrees() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fixture = try JSONDecoder().decode(Fixture.self,
            from: Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/TeX/DOTS_REFERENCE.json")))
        XCTAssertEqual(fixture.distributionSHA256, "8f4f4efac9e80863b0ef9946c004928ad3bd33bbbeabcc8531c605c82a1bb545")
        XCTAssertEqual(fixture.cases.count, 17)
        for row in fixture.cases {
            let command = try XCTUnwrap(KaTeX0191Dots.Command(rawValue: row.command))
            let family: KaTeX0191Dots.AtomFamily? = switch row.family {
            case "binary": .binary
            case "relation": .relation
            case "other": .other
            case nil: nil
            default: throw NSError(domain: "unknown-reference-family", code: 1)
            }
            let actual = KaTeX0191Dots.resolve(command, expandedNext: row.expandedNext, expandedNextFamily: family, future: row.future)
            XCTAssertEqual(actual.map(\.rawValue), row.pieces, "\(row.id): \(row.source)")
        }
    }

    func testSelectionDistinguishesExpandedFutureFromFollowingToken() {
        let selected = KaTeX0191Dots.resolve(.automatic, expandedNext: "\\sum", expandedNextFamily: .other, future: "]")
        XCTAssertEqual(selected, [.centered, .thinSpace])
        let inferred = KaTeX0191Dots.resolve(.automatic, expandedNext: "\\star", expandedNextFamily: .binary, future: "x")
        XCTAssertEqual(inferred, [.centered])
        let negation = KaTeX0191Dots.resolve(.automatic, expandedNext: "\\notin", expandedNextFamily: .other, future: "x")
        XCTAssertEqual(negation, [.centered])
    }
}
