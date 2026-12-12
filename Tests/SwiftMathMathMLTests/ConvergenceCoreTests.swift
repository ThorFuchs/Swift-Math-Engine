import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
import SwiftMathModel
import SwiftMathCatalog
import SwiftMathTeX
import SwiftMathContractFixtures
@testable import SwiftMathMathML

private enum K19 {
    static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
}

@Test func k19Independent240RationalVectorsAndFiniteHalfEvenBoundaries() throws {
    struct Rational: Decodable { let numerator: UInt64; let denominator: UInt64 }
    struct Vector: Decodable { let value: Rational; let unit: FeatureLengthUnit; let style: MathStyle; let token: String }
    struct Vectors: Decodable { let cases: [Vector] }
    let vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: K19.root.appendingPathComponent("Tests/Fixtures/Admission/E19_UNIT_POLICY_VECTORS.json")))
    #expect(vectors.cases.count == 240)
    for row in vectors.cases {
        let value = Double(row.value.numerator) / Double(row.value.denominator)
        let actual = try CoreConvergenceLength.serialize(.init(value: value, unit: row.unit), style: row.style)
        #expect(actual.token == row.token)
        #expect(actual.token.utf8.count <= 30 && !actual.token.contains("e+") && !actual.token.contains("e-"))
    }
    // These terminating nineteen-place rationals also need a fidelity note.
    let down = try CoreConvergenceLength.serialize(.init(value: 0.000016, unit: .sp), style: .text)
    let up = try CoreConvergenceLength.serialize(.init(value: 0.000048, unit: .sp), style: .text)
    #expect(down.token == "0.000000000024414062em" && down.rounded)
    #expect(up.token == "0.000000000073242188em" && up.rounded)
    #expect(try CoreConvergenceLength.serialize(.init(value: 1, unit: .pt), style: .text) == .init(token: "0.1em", rounded: false))
    for value in [Double.nan, .infinity, -.infinity, 0, -1, 1_000_001, 0.0000001, 0.1234567] {
        #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.serialize(.init(value: value, unit: .pt), style: .text) }
    }
    #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.decimal(numerator: 1, denominator: UInt64.max) }
    #expect(throws: CoreConvergenceLength.Failure.self) { _ = try CoreConvergenceLength.decimal(numerator: 1_000_000_000, denominator: 1) }
}



