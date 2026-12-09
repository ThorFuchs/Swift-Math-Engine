import Testing
import SwiftMathModel
@testable import SwiftMathLayout

struct OpenTypeExplicitSpacingTests {
    @Test func signedThinSpaceAndTextEmRemainDistinctAcrossActualFontSizeInputs() throws {
        // Local em inputs represent font MATH percentages. They deliberately
        // differ from the KaTeX .7/.5 multipliers: this is not shared font math.
        for local in [20.0, 16.0, 12.0] {
            let size = try DrawingPoints(local), nominal = try DrawingPoints(20)
            let thin = try OpenTypeExplicitSpaceGeometry.advance(MathGlueIntent.thin, localSize: size)
            let negative = try OpenTypeExplicitSpaceGeometry.advance(MathGlueIntent.negativeThin, localSize: size)
            #expect(thin == -negative)
            #expect(thin == (try OpenTypeExplicitSpaceGeometry.advance(ExplicitSpaceIntent.thinMu,
                                                                      localSize: size, nominalSize: nominal)))
            #expect(try OpenTypeExplicitSpaceGeometry.advance(ExplicitSpaceIntent.em,
                                                            localSize: size, nominalSize: nominal) == 20)
            #expect(try OpenTypeExplicitSpaceGeometry.advance(ExplicitSpaceIntent.negativeThickMu,
                                                            localSize: size, nominalSize: nominal) < negative)
        }
    }

    @Test func explicitGlueDoesNotBecomeAnOperandOrCancelGenuineBinarySpacing() throws {
        let size = try DrawingPoints(18)
        func item(_ atom: AtomClass?) -> OpenTypeExplicitRowSpacing.Entry {
            .init(atomClass: atom, style: .text, localSize: size)
        }
        let result = try OpenTypeExplicitRowSpacing.plan([item(.ordinary),item(nil),item(.binary),item(nil),item(.ordinary)])
        #expect(result.effectiveClasses == [.ordinary,nil,.binary,nil,.ordinary])
        #expect(result.leading == [0,0,4,0,4])
        let unary = try OpenTypeExplicitRowSpacing.plan([item(nil),item(.binary),item(nil),item(.ordinary)])
        #expect(unary.effectiveClasses == [nil,.ordinary,nil,.ordinary])
        #expect(unary.leading == [0,0,0,0])
        let relation = try OpenTypeExplicitRowSpacing.plan([item(.ordinary),item(nil),item(.binary),item(nil),item(.relation)])
        #expect(relation.effectiveClasses == [.ordinary,nil,.ordinary,nil,.relation])
        #expect(relation.leading == [0,0,0,0,5])
    }

    @Test func rightScopedStyleAndItsOwnEmControlAutomaticOperatorSpace() throws {
        let ordinary = OpenTypeExplicitRowSpacing.Entry(atomClass: .ordinary, style: .display, localSize: try .init(20))
        let glue = OpenTypeExplicitRowSpacing.Entry(atomClass: nil, style: .display, localSize: try .init(20))
        let tightOperator = OpenTypeExplicitRowSpacing.Entry(atomClass: .operator, style: .script, localSize: try .init(12))
        let tightBinary = OpenTypeExplicitRowSpacing.Entry(atomClass: .binary, style: .script, localSize: try .init(12))
        let result = try OpenTypeExplicitRowSpacing.plan([ordinary,glue,tightOperator])
        #expect(result.leading == [0,0,2]) // tight ordinary/operator remains3mu, at12pt
        let binary = try OpenTypeExplicitRowSpacing.plan([ordinary,glue,tightBinary,ordinary])
        #expect(binary.leading == [0,0,0,20.0 * 4 / 18])
        #expect(try OpenTypeExplicitRowSpacing.plan([glue,glue]).effectiveClasses == [nil,nil])
        #expect(try OpenTypeExplicitRowSpacing.plan([]).leading.isEmpty)
    }

    @Test func unsupportedSizesAndExcessiveRowsFailWithoutChangingTheNextValidPlan() throws {
        #expect(throws: (any Error).self) {
            try OpenTypeExplicitSpaceGeometry.advance(MathGlueIntent.thin, localSize: .init(0))
        }
        #expect(throws: (any Error).self) {
            try OpenTypeExplicitSpaceGeometry.advance(MathGlueIntent.thin, localSize: .init(4097))
        }
        let entry = OpenTypeExplicitRowSpacing.Entry(atomClass: .ordinary, style: .text, localSize: try .init(20))
        #expect(throws: (any Error).self) {
            try OpenTypeExplicitRowSpacing.plan(Array(repeating: entry, count: 16_385))
        }
        #expect(try OpenTypeExplicitRowSpacing.plan([entry]).leading == [0])
    }
}
