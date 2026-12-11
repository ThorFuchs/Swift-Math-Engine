import Testing
import SwiftMathModel
import SwiftMathFontData
import SwiftMathOpenTypeResources
@testable import SwiftMathLayout

struct OpenTypeW25SourceLengthTests {
    private func data() throws -> OpenTypeFontData {
        let id = try OpenTypeMathResourceIdentity.packaged(.stixTwo)
        return try .init(bytes:Array(OpenTypeMathResources.mathData(.stixTwo)),resource:id.font,mathSHA256:id.mathSHA256)
    }

    @Test func nominalTextUnitsAndActualFontExStayDistinctFromLocalMu() throws {
        let d = try data(), nominal = try DrawingPoints(20)
        for local in [20.0,14,11] {
            let points = try DrawingPoints(local)
            #expect(try OpenTypeSourceLength.points(FeatureLength(value:1,unit:.pt),nominal:nominal,local:points,data:d,settings:.standard) == 2)
            #expect(try OpenTypeSourceLength.points(FeatureLength(value:1,unit:.em),nominal:nominal,local:points,data:d,settings:.standard) == 20)
            #expect(try OpenTypeSourceLength.points(FeatureLength(value:1,unit:.ex),nominal:nominal,local:points,data:d,settings:.standard) == 9.46)
            #expect(try OpenTypeSourceLength.points(FeatureLength(value:18,unit:.mu),nominal:nominal,local:points,data:d,settings:.standard) == local)
        }
    }

    @Test func pinnedAbsoluteRatiosAndTypedTableUnitsKeepTheirActualMeanings() throws {
        let d = try data(), n = try DrawingPoints(20), local = try DrawingPoints(14)
        func f(_ value: Double,_ unit: FeatureLengthUnit) throws -> Double {
            try OpenTypeSourceLength.points(FeatureLength(value:value,unit:unit),nominal:n,local:local,data:d,settings:.standard)
        }
        #expect(try f(1,.pc) == 24)
        #expect(try f(1,.bp) == f(1,.px))
        #expect(abs(try f(1,.in)-f(25.4,.mm)) < 1e-12)
        #expect(abs(try f(1,.cm)-f(10,.mm)) < 1e-12)
        #expect(abs(try f(1,.cc)-f(12,.dd)) < 1e-12)
        #expect(abs(try f(1,.nc)-f(12,.nd)) < 1e-12)
        #expect(try OpenTypeSourceLength.points(TableLength(value:1,unit:.pt),nominal:n,local:local,data:d,settings:.standard) == 2)
        #expect(try OpenTypeSourceLength.points(TableLength(value:1,unit:.ex),nominal:n,local:local,data:d,settings:.standard) == 9.46)
    }

    @Test func signedZeroBoundsAndUnrepresentableScaleRefuseWithoutSubstitution() throws {
        let d = try data(), n = try DrawingPoints(20)
        #expect(try OpenTypeSourceLength.points(FeatureLength(value:-0.0,unit:.pt),nominal:n,local:n,data:d,settings:.standard).sign == .minus)
        for value in [Double.infinity,Double.nan,1025.0] {
            #expect(throws:(any Error).self) {
                try OpenTypeSourceLength.points(FeatureLength(value:value,unit:.pt),nominal:n,local:n,data:d,settings:.standard)
            }
        }
        #expect(throws:(any Error).self) {
            try OpenTypeSourceLength.points(FeatureLength(value:65536,unit:.sp),nominal:n,local:n,data:d,settings:.standard)
        }
        #expect(throws:(any Error).self) {
            try OpenTypeSourceLength.points(FeatureLength(value:1,unit:.pt),nominal:.init(Double.leastNonzeroMagnitude),local:n,data:d,settings:.standard)
        }
        #expect(try OpenTypeSourceLength.points(FeatureLength(value:1,unit:.sp),nominal:n,local:n,data:d,settings:.standard) == 2.0/65536)
    }
}
